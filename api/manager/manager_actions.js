const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

const CITY_COORDS = {
    karachi: { lat: 24.8607, lng: 67.0011 },
    hyderabad: { lat: 25.396, lng: 68.3578 },
    sukkur: { lat: 27.7131, lng: 68.8492 },
    quetta: { lat: 30.1798, lng: 66.975 },
    multan: { lat: 30.1575, lng: 71.5249 },
    faisalabad: { lat: 31.4504, lng: 73.135 },
    lahore: { lat: 31.5204, lng: 74.3587 },
    rawalpindi: { lat: 33.5651, lng: 73.0169 },
    islamabad: { lat: 33.6844, lng: 73.0479 },
    peshawar: { lat: 34.0151, lng: 71.5249 }
};

function getCoords(lat, lng, cityName) {
    if (
        lat !== null &&
        lat !== undefined &&
        lng !== null &&
        lng !== undefined &&
        !Number.isNaN(Number(lat)) &&
        !Number.isNaN(Number(lng)) &&
        Number(lat) !== 0 &&
        Number(lng) !== 0
    ) {
        return { lat: Number(lat), lng: Number(lng) };
    }
    const key = String(cityName || "").trim().toLowerCase();
    return CITY_COORDS[key] || { lat: null, lng: null };
}

function getDistanceKm(lat1, lon1, lat2, lon2) {
    if (lat1 === null || lon1 === null || lat2 === null || lon2 === null) {
        return 999999;
    }
    const toRad = (deg) => (deg * Math.PI) / 180;
    const r = 6371;
    const dLat = toRad(lat2 - lat1);
    const dLon = toRad(lon2 - lon1);
    const a =
        Math.sin(dLat / 2) * Math.sin(dLat / 2) +
        Math.cos(toRad(lat1)) *
            Math.cos(toRad(lat2)) *
            Math.sin(dLon / 2) *
            Math.sin(dLon / 2);
    return r * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function cleanMedName(name) {
    return String(name || "").replace(/\(.*?\)/g, "").trim().toLowerCase();
}

function isMedMatch(invName, reqSummary) {
    const invClean = cleanMedName(invName);
    if (!invClean) {
        return false;
    }

    const parts = String(reqSummary || "").split(",");
    for (let i = 0; i < parts.length; i++) {
        const reqClean = cleanMedName(parts[i]);
        if (reqClean && (invClean.includes(reqClean) || reqClean.includes(invClean))) {
            return true;
        }
    }
    return false;
}

function normalizeFormula(formula) {
    return String(formula || "")
        .toLowerCase()
        .replace(/\s+/g, " ")
        .trim();
}

function getDaysUntilExpiry(expiryDate) {
    if (!expiryDate) {
        return null;
    }
    const raw = String(expiryDate).trim();
    const match = raw.match(/^(\d{4})-(\d{2})-(\d{2})/);
    let expDt = null;
    if (match) {
        expDt = new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
    } else {
        const parsed = new Date(raw);
        if (!Number.isNaN(parsed.getTime())) {
            expDt = new Date(parsed.getFullYear(), parsed.getMonth(), parsed.getDate());
        }
    }
    if (!expDt || Number.isNaN(expDt.getTime())) {
        return null;
    }

    const now = new Date();
    const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const diffMs = expDt.getTime() - todayStart.getTime();
    return Math.floor(diffMs / (1000 * 60 * 60 * 24));
}

function resolveTargetFormulas(invRows, medRows, medicineName, requestedMedId) {
    const formulas = new Set();

    if (requestedMedId && Number(requestedMedId) > 0 && Array.isArray(medRows)) {
        for (let i = 0; i < medRows.length; i++) {
            const m = medRows[i];
            if (Number(m.medicine_id || 0) === Number(requestedMedId)) {
                const normF = normalizeFormula(m.chemical_formula);
                if (normF) formulas.add(normF);
            }
        }
    }

    for (let i = 0; i < (invRows || []).length; i++) {
        const row = invRows[i];
        const sameId =
            requestedMedId &&
            Number(requestedMedId) > 0 &&
            Number(row.medicine_id || 0) === Number(requestedMedId);
        if (sameId || isMedMatch(row.medicine_name, medicineName)) {
            const normF = normalizeFormula(row.chemical_formula);
            if (normF) {
                formulas.add(normF);
            }
        }
    }
    return formulas;
}

function analyzeStock(invRows, whIds, medicineName, medRows = [], requestedMedId = null) {
    let exactUsableQty = 0;
    let altUsableQty = 0;
    let nonUsableQty = 0;
    let nonUsableBatches = 0;

    const targetFormulas = resolveTargetFormulas(invRows, medRows, medicineName, requestedMedId);
    const altMap = {};
    let displayFormula = "";

    for (let i = 0; i < (invRows || []).length; i++) {
        const row = invRows[i];
        const qty = Number(row.quantity) || 0;
        if (qty <= 0) {
            continue;
        }

        const st = String(row.status || "").trim().toLowerCase();
        const isReady = st === "sorted" || st === "verified" || st === "available";
        if (!isReady || !whIds.includes(Number(row.warehouse_id))) {
            continue;
        }

        const rowMedId = Number(row.medicine_id || 0);
        const exactMatch =
            (requestedMedId && Number(requestedMedId) > 0 && rowMedId === Number(requestedMedId)) ||
            isMedMatch(row.medicine_name, medicineName);

        const rowNormFormula = normalizeFormula(row.chemical_formula);
        const sameFormulaMatch =
            !exactMatch &&
            rowNormFormula.length > 0 &&
            targetFormulas.has(rowNormFormula);

        if (!exactMatch && !sameFormulaMatch) {
            continue;
        }

        const daysLeft = getDaysUntilExpiry(row.expiry_date);
        if (daysLeft !== null && daysLeft < 3) {
            if (exactMatch) {
                nonUsableQty += qty;
                nonUsableBatches += 1;
            }
            continue;
        }

        if (exactMatch) {
            exactUsableQty += qty;
            if (!displayFormula && row.chemical_formula) {
                displayFormula = String(row.chemical_formula).trim();
            }
        } else if (sameFormulaMatch) {
            altUsableQty += qty;
            if (!displayFormula && row.chemical_formula) {
                displayFormula = String(row.chemical_formula).trim();
            }
            const altName = String(row.medicine_name || "Alternative").trim();
            const mapKey = rowMedId > 0 ? `id_${rowMedId}` : `name_${altName.toLowerCase()}`;
            if (!altMap[mapKey]) {
                altMap[mapKey] = {
                    medicine_id: rowMedId > 0 ? rowMedId : null,
                    medicine_name: altName,
                    chemical_formula: String(row.chemical_formula || "").trim(),
                    usable_qty: 0
                };
            }
            altMap[mapKey].usable_qty += qty;
        }
    }

    const alternatives = Object.values(altMap).sort((a, b) => b.usable_qty - a.usable_qty);
    const combinedUsableQty = exactUsableQty + altUsableQty;

    return {
        exact_usable_qty: exactUsableQty,
        alt_usable_qty: altUsableQty,
        usable_qty: combinedUsableQty,
        chemical_formula: displayFormula,
        alternatives: alternatives,
        non_usable_qty: nonUsableQty,
        non_usable_batches: nonUsableBatches
    };
}

async function getExcludedWarehouseIds(orderId, currentWhId) {
    const excluded = new Set();
    if (currentWhId && Number(currentWhId) > 0) {
        excluded.add(Number(currentWhId));
    }
    if (orderId && Number(orderId) > 0) {
        const trRes = await queryDb(
            "SELECT from_warehouse_id, to_warehouse_id FROM dbo.stock_transfers WHERE order_id = @orderId",
            { orderId: Number(orderId) }
        );
        for (let i = 0; i < (trRes.recordset || []).length; i++) {
            const r = trRes.recordset[i];
            if (r.from_warehouse_id) excluded.add(Number(r.from_warehouse_id));
            if (r.to_warehouse_id) excluded.add(Number(r.to_warehouse_id));
        }
    }
    return excluded;
}

async function findNearestNextWarehouse(orderId, currentWhId, currentCity, originLat, originLng, medName, reqQty) {
    const whRes = await queryDb(
        "SELECT w.warehouse_id, w.city_id, w.manager_id, w.latitude AS wh_lat, w.longitude AS wh_lng, c.name AS city_name, u.latitude AS mgr_lat, u.longitude AS mgr_lng FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id LEFT JOIN dbo.users u ON w.manager_id = u.user_id"
    );
    const invRes = await queryDb(
        "SELECT warehouse_id, medicine_id, medicine_name, chemical_formula, quantity, expiry_date, status FROM dbo.inventory"
    );

    const excludedIds = await getExcludedWarehouseIds(orderId, currentWhId);
    const origin = getCoords(originLat, originLng, currentCity);
    const allWh = whRes.recordset || [];
    const allInv = invRes.recordset || [];
    const candidates = [];

    for (let i = 0; i < allWh.length; i++) {
        const w = allWh[i];
        const wid = Number(w.warehouse_id);
        if (excludedIds.has(wid)) {
            continue;
        }

        const stockInfo = analyzeStock(allInv, [wid], medName);
        const avail = stockInfo.usable_qty;

        const lat = w.wh_lat !== null && w.wh_lat !== undefined ? w.wh_lat : w.mgr_lat;
        const lng = w.wh_lng !== null && w.wh_lng !== undefined ? w.wh_lng : w.mgr_lng;
        const dest = getCoords(lat, lng, w.city_name);
        const dist = getDistanceKm(origin.lat, origin.lng, dest.lat, dest.lng);

        candidates.push({
            warehouse_id: wid,
            city_id: Number(w.city_id || 0),
            city_name: w.city_name || "Warehouse #" + wid,
            avail: avail,
            exact_avail: stockInfo.exact_usable_qty,
            alt_avail: stockInfo.alt_usable_qty,
            has_enough_stock: avail >= reqQty,
            non_usable_qty: stockInfo.non_usable_qty,
            dist: dist
        });
    }

    if (candidates.length === 0) {
        return null;
    }

    candidates.sort((a, b) => {
        if (a.has_enough_stock !== b.has_enough_stock) {
            return a.has_enough_stock ? -1 : 1;
        }
        return a.dist - b.dist;
    });

    const clonedCandidates = candidates.map((c) => ({ ...c }));
    return {
        ...candidates[0],
        all_candidates: clonedCandidates
    };
}

async function isRiderBusy(riderId, ignoreOrderIds = []) {
    const ignoreSet = new Set(
        (Array.isArray(ignoreOrderIds) ? ignoreOrderIds : [ignoreOrderIds])
            .map((id) => Number(id || 0))
            .filter((id) => id > 0)
    );

    const donRes = await queryDb(
        "SELECT donation_id, status FROM dbo.donations WHERE rider_id = @riderId",
        { riderId: Number(riderId) }
    );
    const dons = donRes.recordset || [];
    for (let i = 0; i < dons.length; i++) {
        const st = String(dons[i].status || "").trim().toLowerCase();
        if (st && st !== "delivered" && st !== "completed" && st !== "rejected" && st !== "cancelled") {
            return true;
        }
    }

    const ordRes = await queryDb(
        "SELECT order_id, status FROM dbo.ngo_orders WHERE rider_id = @riderId",
        { riderId: Number(riderId) }
    );
    const ords = ordRes.recordset || [];
    for (let i = 0; i < ords.length; i++) {
        const oid = Number(ords[i].order_id || 0);
        if (ignoreSet.has(oid)) {
            continue;
        }
        const st = String(ords[i].status || "").trim().toLowerCase();
        if (st && st !== "delivered" && st !== "completed" && st !== "rejected" && st !== "cancelled") {
            return true;
        }
    }

    return false;
}

async function getManagerContext(email) {
    const cleanEmail = decodeURIComponent(String(email || "")).trim().toLowerCase();
    const uRes = await queryDb(
        "SELECT TOP 1 user_id, full_name, city_id FROM dbo.users WHERE LOWER(email) = @email",
        { email: cleanEmail }
    );

    if (uRes.recordset.length === 0) {
        return null;
    }

    const mgr = uRes.recordset[0];
    const cityId = Number(mgr.city_id || 0);
    let cityName = "";
    const whSet = new Set();

    const byMgr = await queryDb(
        "SELECT warehouse_id FROM dbo.warehouses WHERE manager_id = @uid",
        { uid: Number(mgr.user_id) }
    );
    for (let i = 0; i < (byMgr.recordset || []).length; i++) {
        whSet.add(Number(byMgr.recordset[i].warehouse_id));
    }

    if (cityId > 0) {
        const cRes = await queryDb(
            "SELECT TOP 1 name FROM dbo.cities WHERE city_id = @cityId",
            { cityId: cityId }
        );
        if (cRes.recordset.length > 0) {
            cityName = String(cRes.recordset[0].name || "").trim().toLowerCase();
        }

        const byCity = await queryDb(
            "SELECT warehouse_id FROM dbo.warehouses WHERE city_id = @cityId",
            { cityId: cityId }
        );
        for (let i = 0; i < (byCity.recordset || []).length; i++) {
            whSet.add(Number(byCity.recordset[i].warehouse_id));
        }
    }

    const warehouseIds = Array.from(whSet);
    return {
        user_id: Number(mgr.user_id),
        full_name: mgr.full_name,
        city_id: cityId,
        city_name: cityName,
        warehouse_id: warehouseIds.length > 0 ? warehouseIds[0] : null,
        warehouse_ids: warehouseIds
    };
}

async function handleGetManagerOrders(req, res) {
    try {
        const rawEmail = req.query.email || req.params.email || "";
        const ctx = await getManagerContext(rawEmail);
        if (!ctx) {
            return res.status(404).json({
                success: false,
                message: "Manager not found."
            });
        }

        const onlyPending = String(req.query.only_pending || "").trim().toLowerCase() === "true";

        const ordRes = await queryDb("SELECT * FROM dbo.ngo_orders ORDER BY order_id ASC");
        const itemsRes = await queryDb(
            "SELECT id, order_id, medicine_id, substitute_medicine_id, quantity_given FROM dbo.ngo_order_items"
        );
        const usersRes = await queryDb("SELECT user_id, full_name, email, phone, city_id, latitude, longitude FROM dbo.users");
        const invRes = await queryDb("SELECT warehouse_id, medicine_id, medicine_name, chemical_formula, quantity, expiry_date, status FROM dbo.inventory");
        const medRes = await queryDb("SELECT medicine_id, name, chemical_formula FROM dbo.medicines");

        const orders = ordRes.recordset || [];
        const orderItems = itemsRes.recordset || [];
        const users = usersRes.recordset || [];
        const invRows = invRes.recordset || [];
        const medRows = medRes.recordset || [];
        const mappedOrders = [];

        for (let i = 0; i < orders.length; i++) {
            const o = orders[i];
            const ngoId = Number(o.ngo_user_id || 0);

            let ngoUser = null;
            for (let u = 0; u < users.length; u++) {
                if (Number(users[u].user_id) === ngoId) {
                    ngoUser = users[u];
                    break;
                }
            }

            const hasWh = o.warehouse_id !== null && o.warehouse_id !== undefined && Number(o.warehouse_id) > 0;
            let belongsToManager = false;

            if (hasWh) {
                belongsToManager = ctx.warehouse_ids.includes(Number(o.warehouse_id));
            } else {
                const cityMatch =
                    ctx.city_id > 0 && ngoUser && Number(ngoUser.city_id) === ctx.city_id;
                const addrMatch =
                    ctx.city_name.length > 0 &&
                    String(o.delivery_address || "").toLowerCase().includes(ctx.city_name);
                belongsToManager = cityMatch || addrMatch;
            }

            if (!belongsToManager) {
                continue;
            }

            const normStatus = String(o.status || "pending").trim().toLowerCase();
            const hasRider = o.rider_id !== null && o.rider_id !== undefined && Number(o.rider_id) > 0;
            const readyForRider = normStatus === "van_prepared" && !hasRider;

            if (onlyPending) {
                if (normStatus !== "pending" && !readyForRider) {
                    continue;
                }
            }

            let rider = null;
            if (hasRider) {
                for (let u = 0; u < users.length; u++) {
                    if (Number(users[u].user_id) === Number(o.rider_id)) {
                        rider = users[u];
                        break;
                    }
                }
            }

            const matchingItem = orderItems.find(
                (it) => Number(it.order_id) === Number(o.order_id)
            );
            const requestedMedId =
                matchingItem && matchingItem.medicine_id
                    ? Number(matchingItem.medicine_id)
                    : null;
            const substituteMedId =
                matchingItem && matchingItem.substitute_medicine_id
                    ? Number(matchingItem.substitute_medicine_id)
                    : null;
            const quantityGiven =
                matchingItem && matchingItem.quantity_given !== null && matchingItem.quantity_given !== undefined
                    ? Number(matchingItem.quantity_given)
                    : 0;

            let substituteMedicineName = null;
            if (substituteMedId) {
                const subMed = medRows.find(
                    (m) => Number(m.medicine_id || 0) === substituteMedId
                );
                if (subMed) {
                    substituteMedicineName = subMed.name || `Medicine #${substituteMedId}`;
                } else {
                    const subInv = invRows.find(
                        (r) => Number(r.medicine_id || 0) === substituteMedId
                    );
                    substituteMedicineName = subInv ? subInv.medicine_name : `Medicine #${substituteMedId}`;
                }
            }

            const medSummary = o.medicines_summary || "Medicine Request";
            const reqQty = Number(o.total_quantity || o.package_count || 0);
            const currentWhIds = o.warehouse_id ? [Number(o.warehouse_id)] : ctx.warehouse_ids;
            const stockInfo = analyzeStock(invRows, currentWhIds, medSummary, medRows, requestedMedId);

            const exactQty = stockInfo.exact_usable_qty;
            const altQty = stockInfo.alt_usable_qty;
            const availQty = stockInfo.usable_qty;
            const hasExactStock = exactQty >= reqQty;
            const hasSufficientStock = availQty >= reqQty;
            const usesSameFormulaAlt =
                Boolean(substituteMedId) || (!hasExactStock && hasSufficientStock && altQty > 0);

            const returnedByDispatcher =
                normStatus === "pending" &&
                o.dispatcher_id !== null &&
                o.dispatcher_id !== undefined;
            const isShortStock = !readyForRider && (returnedByDispatcher || !hasSufficientStock);

            const originLat = o.latitude !== null && o.latitude !== undefined ? o.latitude : (ngoUser ? ngoUser.latitude : null);
            const originLng = o.longitude !== null && o.longitude !== undefined ? o.longitude : (ngoUser ? ngoUser.longitude : null);
            const orderCity = o.city || ctx.city_name;

            const nextCandidate = await findNearestNextWarehouse(
                o.order_id,
                o.warehouse_id || ctx.warehouse_id,
                orderCity,
                originLat,
                originLng,
                medSummary,
                reqQty
            );

            mappedOrders.push({
                request_id: o.order_id,
                order_code: o.order_code || `#NGO-${o.order_id}`,
                ngo_user_id: ngoId,
                ngo_name: o.ngo_name || (ngoUser ? ngoUser.full_name : "NGO #" + (ngoId || "")),
                ngo_phone: ngoUser ? ngoUser.phone : "",
                rider_id: o.rider_id || null,
                rider_name: rider ? rider.full_name : (o.rider_name || null),
                medicine_id: requestedMedId,
                substitute_medicine_id: substituteMedId,
                substitute_medicine_name: substituteMedicineName,
                quantity_given: quantityGiven,
                medicine_name: medSummary,
                chemical_formula: stockInfo.chemical_formula,
                quantity: reqQty,
                exact_available_qty: exactQty,
                alt_available_qty: altQty,
                available_qty: availQty,
                total_stock: availQty,
                uses_same_formula_alt: usesSameFormulaAlt,
                alternative_medicines: stockInfo.alternatives,
                non_usable_qty: stockInfo.non_usable_qty,
                non_usable_batches: stockInfo.non_usable_batches,
                can_accept: hasSufficientStock,
                is_short_stock: isShortStock,
                ready_for_rider: readyForRider,
                next_warehouse_id: nextCandidate ? nextCandidate.warehouse_id : null,
                next_warehouse_name: nextCandidate ? nextCandidate.city_name : null,
                next_warehouse_stock: nextCandidate ? nextCandidate.avail : 0,
                next_warehouse_has_stock: nextCandidate ? nextCandidate.has_enough_stock : false,
                available_warehouses: nextCandidate ? nextCandidate.all_candidates : [],
                no_more_warehouses: isShortStock && !nextCandidate,
                reason: o.reason || "",
                delivery_address: o.delivery_address || "",
                status: o.status || "pending"
            });
        }

        return res.json({
            success: true,
            orders: mappedOrders
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.get("/manager/orders", handleGetManagerOrders);
router.get("/manager/orders/:email", handleGetManagerOrders);

router.post("/manager/order-action", async (req, res) => {
    const requestId = Number(req.body.request_id || req.body.order_id);
    const rawIds = Array.isArray(req.body.request_ids) && req.body.request_ids.length > 0
        ? req.body.request_ids
        : [requestId];
    const requestIds = rawIds
        .map((id) => Number(id || 0))
        .filter((id) => id > 0);

    const norm = String(req.body.status || req.body.action || "").trim().toLowerCase();
    const riderId = Number(req.body.rider_id || 0);
    const chosenToWhId = Number(req.body.to_warehouse_id || 0);

    try {
        const ordRes = await queryDb(
            "SELECT TOP 1 * FROM dbo.ngo_orders WHERE order_id = @orderId",
            { orderId: requestId }
        );

        if (ordRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "NGO order not found."
            });
        }

        const ord = ordRes.recordset[0];

        if (
            norm === "not_available" ||
            norm === "cancel" ||
            norm === "cancelled" ||
            norm === "reject" ||
            norm === "rejected"
        ) {
            const updatedReason = `${ord.reason || ""} [Rejected by Manager]`.trim();
            await queryDb(
                "UPDATE dbo.ngo_orders SET status = 'rejected', reason = @reason WHERE order_id = @orderId",
                { reason: updatedReason, orderId: requestId }
            );
            return res.json({
                success: true,
                status: "rejected",
                message: "NGO order rejected."
            });
        }

        if (
            norm === "transfer" ||
            norm === "transfer_nearest" ||
            norm === "transfer_to_nearest_warehouse" ||
            norm === "pass_order"
        ) {
            let originLat = ord.latitude;
            let originLng = ord.longitude;

            if ((originLat === null || originLat === undefined) && ord.ngo_user_id) {
                const ngoU = await queryDb(
                    "SELECT TOP 1 latitude, longitude FROM dbo.users WHERE user_id = @uid",
                    { uid: Number(ord.ngo_user_id) }
                );
                if (ngoU.recordset.length > 0) {
                    originLat = ngoU.recordset[0].latitude;
                    originLng = ngoU.recordset[0].longitude;
                }
            }

            let currentCityName = ord.city || "";
            if (!currentCityName && ord.warehouse_id) {
                const whC = await queryDb(
                    "SELECT TOP 1 c.name AS city_name FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id WHERE w.warehouse_id = @whId",
                    { whId: Number(ord.warehouse_id) }
                );
                if (whC.recordset.length > 0) {
                    currentCityName = whC.recordset[0].city_name || "";
                }
            }

            const reqQty = Number(ord.total_quantity || ord.package_count || 1);
            const bestCandidate = await findNearestNextWarehouse(
                requestId,
                ord.warehouse_id,
                currentCityName,
                originLat,
                originLng,
                ord.medicines_summary,
                reqQty
            );

            let nextWh = null;
            if (chosenToWhId > 0 && bestCandidate && Array.isArray(bestCandidate.all_candidates)) {
                nextWh =
                    bestCandidate.all_candidates.find(
                        (c) => Number(c.warehouse_id) === chosenToWhId
                    ) || bestCandidate;
            } else {
                nextWh = bestCandidate;
            }

            if (!nextWh) {
                const updatedReason = `${ord.reason || ""} [Rejected - No Remaining Warehouses]`.trim();
                await queryDb(
                    "UPDATE dbo.ngo_orders SET status = 'rejected', reason = @reason WHERE order_id = @orderId",
                    { reason: updatedReason, orderId: requestId }
                );
                return res.json({
                    success: true,
                    status: "rejected",
                    not_available: true,
                    message: "No other unvisited warehouses remain. Order rejected."
                });
            }

            await queryDb(
                "UPDATE dbo.ngo_orders SET warehouse_id = @toWhId, city = @toCity, status = 'pending', rider_id = NULL, dispatcher_id = NULL WHERE order_id = @orderId",
                {
                    toWhId: nextWh.warehouse_id,
                    toCity: nextWh.city_name,
                    orderId: requestId
                }
            );

            if (ord.warehouse_id && Number(ord.warehouse_id) !== Number(nextWh.warehouse_id)) {
                await queryDb(
                    "INSERT INTO dbo.stock_transfers (from_warehouse_id, to_warehouse_id, order_id, medicine_name, quantity, from_city, to_city, status) VALUES (@fromWh, @toWh, @orderId, @medName, @qty, @fromCity, @toCity, 'requested')",
                    {
                        fromWh: Number(ord.warehouse_id),
                        toWh: Number(nextWh.warehouse_id),
                        orderId: requestId,
                        medName: ord.medicines_summary || "Medicine Request",
                        qty: reqQty,
                        fromCity: currentCityName,
                        toCity: nextWh.city_name
                    }
                );
            }

            return res.json({
                success: true,
                transferred_to_warehouse_id: nextWh.warehouse_id,
                transferred_to_city: nextWh.city_name,
                next_warehouse_low_stock: !nextWh.has_enough_stock,
                message: nextWh.has_enough_stock
                    ? `Order transferred to ${nextWh.city_name} warehouse!`
                    : `Order passed to ${nextWh.city_name} warehouse (also low on stock: ${nextWh.avail} units).`
            });
        }

        if (norm === "assign" || norm === "riderassigned" || norm === "rider_assigned") {
            if (!riderId) {
                return res.status(400).json({
                    success: false,
                    message: "Please select a rider to assign."
                });
            }

            const riderRes = await queryDb(
                "SELECT TOP 1 u.user_id, u.full_name FROM dbo.users u INNER JOIN dbo.roles r ON u.role_id = r.role_id WHERE u.user_id = @rid AND LOWER(r.role_name) = 'rider' AND u.is_active = 1",
                { rid: riderId }
            );

            if (riderRes.recordset.length === 0) {
                return res.status(400).json({
                    success: false,
                    message: "Selected rider is not valid or not active."
                });
            }

            const readyIds = [];
            for (const id of requestIds) {
                const checkRes = await queryDb(
                    "SELECT TOP 1 order_id, status, rider_id FROM dbo.ngo_orders WHERE order_id = @orderId",
                    { orderId: id }
                );
                if (checkRes.recordset.length > 0) {
                    const row = checkRes.recordset[0];
                    const st = String(row.status || "").trim().toLowerCase();
                    const hasRider = row.rider_id !== null && row.rider_id !== undefined && Number(row.rider_id) > 0;
                    if (st === "van_prepared" && !hasRider) {
                        readyIds.push(Number(row.order_id));
                    }
                }
            }

            if (readyIds.length === 0) {
                return res.status(400).json({
                    success: false,
                    message: "No prepared orders ready for rider assignment."
                });
            }

            const busy = await isRiderBusy(riderId, readyIds);
            if (busy) {
                return res.status(400).json({
                    success: false,
                    message: "Selected rider is currently busy on another active delivery."
                });
            }

            const riderName = riderRes.recordset[0].full_name || "";

            for (const id of readyIds) {
                await queryDb(
                    "UPDATE dbo.ngo_orders SET rider_id = @rid, rider_name = @rName, status = 'rider_assigned' WHERE order_id = @orderId",
                    {
                        rid: riderId,
                        rName: riderName,
                        orderId: id
                    }
                );
            }

            await queryDb(
                "UPDATE dbo.users SET is_available = 0 WHERE user_id = @rid",
                { rid: riderId }
            );

            return res.json({
                success: true,
                status: "rider_assigned",
                rider_id: riderId,
                rider_name: riderName,
                assigned_count: readyIds.length,
                message: readyIds.length > 1
                    ? `Rider ${riderName} assigned to ${readyIds.length} prepared orders from this NGO!`
                    : `Rider ${riderName} assigned to NGO order!`
            });
        }

        if (norm === "approved" || norm === "stock_verified") {
            const invRes = await queryDb(
                "SELECT warehouse_id, medicine_id, medicine_name, chemical_formula, quantity, expiry_date, status FROM dbo.inventory"
            );
            const itemsRes = await queryDb(
                "SELECT id, order_id, medicine_id, quantity_requested FROM dbo.ngo_order_items WHERE order_id = @orderId",
                { orderId: requestId }
            );
            const medRes = await queryDb(
                "SELECT medicine_id, name, chemical_formula FROM dbo.medicines"
            );

            const invRows = invRes.recordset || [];
            const orderItemRows = itemsRes.recordset || [];
            const medRows = medRes.recordset || [];
            const firstItem = orderItemRows.length > 0 ? orderItemRows[0] : null;
            const requestedMedId = firstItem && firstItem.medicine_id ? Number(firstItem.medicine_id) : null;

            const reqQty = Number(ord.total_quantity || ord.package_count || (firstItem ? firstItem.quantity_requested : 0) || 0);
            const targetWhIds = ord.warehouse_id ? [Number(ord.warehouse_id)] : [];
            const stockInfo = analyzeStock(invRows, targetWhIds, ord.medicines_summary || "", medRows, requestedMedId);
            const availQty = stockInfo.usable_qty;

            if (reqQty > 0 && availQty < reqQty) {
                const nonUsableNote = stockInfo.non_usable_qty > 0
                    ? ` (${stockInfo.non_usable_qty} units have <3 days expiry and are non-usable)`
                    : "";
                return res.status(400).json({
                    success: false,
                    message: `Insufficient usable stock in warehouse (Exact: ${stockInfo.exact_usable_qty}, Same-Formula Alt: ${stockInfo.alt_usable_qty}, Required: ${reqQty})${nonUsableNote}. Cannot accept order.`
                });
            }

            let updatedSummary = ord.medicines_summary || "Medicine Request";
            let updatedReason = ord.reason || "";
            let responseMessage = "NGO Order approved and sent to dispatcher!";
            let substituteMedId = null;
            const qtyGiven = reqQty > 0 ? Math.min(reqQty, availQty) : availQty;

            if (stockInfo.exact_usable_qty < reqQty && stockInfo.alternatives.length > 0) {
                const primaryAlt = stockInfo.alternatives[0];
                substituteMedId = primaryAlt.medicine_id || null;

                if (!substituteMedId && medRows.length > 0) {
                    const matchedMed = medRows.find(
                        (m) => cleanMedName(m.name) === cleanMedName(primaryAlt.medicine_name)
                    );
                    if (matchedMed) {
                        substituteMedId = Number(matchedMed.medicine_id || 0) || null;
                    }
                }

                const altNames = stockInfo.alternatives
                    .map((a) => `${a.medicine_name} (${a.usable_qty} avail)`)
                    .join(", ");
                const formulaTag = stockInfo.chemical_formula
                    ? ` [Same Formula: ${stockInfo.chemical_formula}]`
                    : " [Same Formula]";

                if (!updatedSummary.toLowerCase().includes("same formula")) {
                    updatedSummary = `${updatedSummary} + Same-Formula Alt: ${stockInfo.alternatives.map((a) => a.medicine_name).join(", ")}${formulaTag}`;
                }
                updatedReason = `${updatedReason} [Substituted with same-formula medicine: ${altNames}]`.trim();
                responseMessage = `Order approved using same-formula alternative (${altNames})!`;
            }

            if (firstItem) {
                await queryDb(
                    `UPDATE dbo.ngo_order_items
                     SET substitute_medicine_id = @subMedId,
                         quantity_given = @qtyGiven
                     WHERE id = @itemId`,
                    {
                        subMedId: substituteMedId,
                        qtyGiven: qtyGiven,
                        itemId: Number(firstItem.id)
                    }
                );
            }

            await queryDb(
                "UPDATE dbo.ngo_orders SET status = 'stock_verified', medicines_summary = @medSummary, reason = @reason, dispatcher_id = NULL WHERE order_id = @orderId",
                {
                    medSummary: updatedSummary,
                    reason: updatedReason,
                    orderId: requestId
                }
            );

            return res.json({
                success: true,
                status: "stock_verified",
                substitute_medicine_id: substituteMedId,
                quantity_given: qtyGiven,
                message: responseMessage
            });
        }

        await queryDb(
            "UPDATE dbo.ngo_orders SET status = 'rejected' WHERE order_id = @orderId",
            { orderId: requestId }
        );

        return res.json({
            success: true,
            status: "rejected",
            message: "NGO Order rejected!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;