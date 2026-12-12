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

function isMedMatch(invName, reqSummary) {
    const invClean = String(invName || "").replace(/\(.*?\)/g, "").trim().toLowerCase();
    if (!invClean) {
        return false;
    }

    const parts = String(reqSummary || "").split(",");
    for (let i = 0; i < parts.length; i++) {
        const reqClean = parts[i].replace(/\(.*?\)/g, "").trim().toLowerCase();
        if (reqClean && (invClean.includes(reqClean) || reqClean.includes(invClean))) {
            return true;
        }
    }
    return false;
}

function sumReadyStock(invRows, whIds, medicineName) {
    let total = 0;
    for (let i = 0; i < (invRows || []).length; i++) {
        const row = invRows[i];
        const st = String(row.status || "").trim().toLowerCase();
        const isReady = st === "sorted" || st === "verified" || st === "available";
        if (
            isReady &&
            whIds.includes(Number(row.warehouse_id)) &&
            isMedMatch(row.medicine_name, medicineName)
        ) {
            total = total + (Number(row.quantity) || 0);
        }
    }
    return total;
}

async function isRiderBusy(riderId, ignoreOrderId) {
    const donRes = await queryDb(
        "SELECT donation_id, status FROM dbo.donations WHERE rider_id = @riderId",
        { riderId: Number(riderId) }
    );
    const dons = donRes.recordset || [];
    for (let i = 0; i < dons.length; i++) {
        const st = String(dons[i].status || "").trim().toLowerCase();
        if (st !== "delivered" && st !== "completed" && st !== "rejected") {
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
        if (ignoreOrderId && oid === Number(ignoreOrderId)) {
            continue;
        }
        const st = String(ords[i].status || "").trim().toLowerCase();
        if (st !== "delivered" && st !== "completed" && st !== "rejected") {
            return true;
        }
    }

    return false;
}

async function findNearestWarehouse(currentWhId, currentCity, originLat, originLng, medName, reqQty) {
    const whRes = await queryDb(
        "SELECT w.warehouse_id, w.city_id, w.manager_id, w.latitude AS wh_lat, w.longitude AS wh_lng, c.name AS city_name, u.latitude AS mgr_lat, u.longitude AS mgr_lng FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id LEFT JOIN dbo.users u ON w.manager_id = u.user_id"
    );
    const invRes = await queryDb(
        "SELECT warehouse_id, medicine_name, quantity, status FROM dbo.inventory"
    );

    const origin = getCoords(originLat, originLng, currentCity);
    const allWh = whRes.recordset || [];
    const allInv = invRes.recordset || [];
    const candidates = [];

    for (let i = 0; i < allWh.length; i++) {
        const w = allWh[i];
        const wid = Number(w.warehouse_id);
        if (wid === Number(currentWhId || 0)) {
            continue;
        }

        const avail = sumReadyStock(allInv, [wid], medName);
        const lat = w.wh_lat !== null && w.wh_lat !== undefined ? w.wh_lat : w.mgr_lat;
        const lng = w.wh_lng !== null && w.wh_lng !== undefined ? w.wh_lng : w.mgr_lng;
        const dest = getCoords(lat, lng, w.city_name);
        const dist = getDistanceKm(origin.lat, origin.lng, dest.lat, dest.lng);

        candidates.push({
            warehouse_id: wid,
            city_id: Number(w.city_id || 0),
            city_name: w.city_name || "Warehouse #" + wid,
            avail: avail,
            dist: dist
        });
    }

    const withStock = [];
    for (let i = 0; i < candidates.length; i++) {
        if (candidates[i].avail > 0) {
            withStock.push(candidates[i]);
        }
    }

    if (withStock.length > 0) {
        withStock.sort((a, b) => {
            const aEnough = a.avail >= reqQty;
            const bEnough = b.avail >= reqQty;
            if (aEnough !== bEnough) {
                return aEnough ? -1 : 1;
            }
            return a.dist - b.dist;
        });
        return withStock[0];
    }

    candidates.sort((a, b) => a.dist - b.dist);
    return candidates.length > 0 ? candidates[0] : null;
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

router.get("/manager/donations/:email", async (req, res) => {
    try {
        const ctx = await getManagerContext(req.params.email);
        if (!ctx) {
            return res.status(404).json({
                success: false,
                message: "Manager not found."
            });
        }

        const donRes = await queryDb("SELECT * FROM dbo.donations ORDER BY donation_id DESC");
        const usersRes = await queryDb("SELECT user_id, full_name, phone, city_id FROM dbo.users");
        const whRes = await queryDb("SELECT warehouse_id, city_id FROM dbo.warehouses");
        const itemsRes = await queryDb("SELECT * FROM dbo.donation_items");

        const donations = donRes.recordset || [];
        const users = usersRes.recordset || [];
        const warehouses = whRes.recordset || [];
        const items = itemsRes.recordset || [];
        const filtered = [];

        for (let i = 0; i < donations.length; i++) {
            const d = donations[i];
            let donor = null;
            for (let u = 0; u < users.length; u++) {
                if (Number(users[u].user_id) === Number(d.donor_id)) {
                    donor = users[u];
                    break;
                }
            }

            let wh = null;
            for (let w = 0; w < warehouses.length; w++) {
                if (Number(warehouses[w].warehouse_id) === Number(d.warehouse_id)) {
                    wh = warehouses[w];
                    break;
                }
            }

            // Strictly scope donations to this warehouse/city (never leak another warehouse's donations)
            const hasWh = d.warehouse_id !== null && d.warehouse_id !== undefined && Number(d.warehouse_id) > 0;
            let belongs = false;

            if (hasWh) {
                belongs =
                    ctx.warehouse_ids.includes(Number(d.warehouse_id)) ||
                    (ctx.city_id > 0 && wh && Number(wh.city_id) === ctx.city_id);
            } else {
                const resolvedCityId = Number(d.city_id || (donor ? donor.city_id : 0) || 0);
                const addrMatch =
                    ctx.city_name.length > 0 &&
                    String(d.pickup_address || "").toLowerCase().includes(ctx.city_name);
                belongs = (ctx.city_id > 0 && resolvedCityId === ctx.city_id) || addrMatch;
            }

            if (!belongs) {
                continue;
            }

            let rider = null;
            if (d.rider_id) {
                for (let u = 0; u < users.length; u++) {
                    if (Number(users[u].user_id) === Number(d.rider_id)) {
                        rider = users[u];
                        break;
                    }
                }
            }

            let item = null;
            for (let k = 0; k < items.length; k++) {
                if (Number(items[k].donation_id) === Number(d.donation_id)) {
                    item = items[k];
                    break;
                }
            }

            let expStr = "";
            if (item && item.expiry_date) {
                expStr = String(item.expiry_date).split("T")[0];
            }

            filtered.push({
                donation_id: d.donation_id,
                donor_name: donor ? donor.full_name : "Donor #" + d.donor_id,
                donor_phone: donor ? donor.phone : "",
                rider_id: d.rider_id || null,
                rider_name: rider ? rider.full_name : null,
                medicine_name: d.medicine_name || "Medicine",
                quantity: Number(d.quantity) || 0,
                pickup_address: d.pickup_address || "",
                notes: d.notes || "",
                pack_condition: item && item.pack_condition ? item.pack_condition : "Sealed",
                expiry_date: expStr,
                status: d.status || "pending"
            });
        }

        return res.json({
            success: true,
            donations: filtered
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/manager/active-riders/:email", async (req, res) => {
    try {
        const ctx = await getManagerContext(req.params.email);
        if (!ctx) {
            return res.status(404).json({
                success: false,
                message: "Manager not found."
            });
        }

        const roleRes = await queryDb(
            "SELECT TOP 1 role_id FROM dbo.roles WHERE LOWER(LTRIM(RTRIM(role_name))) = 'rider'"
        );
        if (roleRes.recordset.length === 0) {
            return res.json({
                success: true,
                riders: []
            });
        }

        const riderRoleId = Number(roleRes.recordset[0].role_id);
        const ridersRes = await queryDb(
            "SELECT user_id, full_name, phone, email FROM dbo.users WHERE city_id = @cityId AND role_id = @roleId AND LOWER(approval_status) = 'approved' AND is_active = 1 ORDER BY full_name ASC",
            { cityId: ctx.city_id, roleId: riderRoleId }
        );

        const allRiders = ridersRes.recordset || [];
        const freeRiders = [];

        for (let i = 0; i < allRiders.length; i++) {
            const r = allRiders[i];
            const busy = await isRiderBusy(Number(r.user_id), 0);
            if (!busy) {
                freeRiders.push(r);
            }
        }

        return res.json({
            success: true,
            riders: freeRiders
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/manager/donation-action", async (req, res) => {
    const donationId = Number(req.body.donation_id);
    const normalizedAction = String(req.body.action || "").trim().toLowerCase();
    const riderId = req.body.rider_id;
    const managerEmail = req.body.manager_email;

    try {
        const donRes = await queryDb(
            "SELECT TOP 1 * FROM dbo.donations WHERE donation_id = @donId",
            { donId: donationId }
        );

        if (donRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Donation not found."
            });
        }

        const don = donRes.recordset[0];
        const isApproved =
            normalizedAction === "approved" ||
            normalizedAction === "accept" ||
            normalizedAction === "accepted" ||
            normalizedAction === "assign";

        if (!isApproved) {
            await queryDb(
                "UPDATE dbo.donations SET status = 'rejected' WHERE donation_id = @donId",
                { donId: donationId }
            );
            await queryDb(
                "UPDATE dbo.donation_items SET review_status = 'rejected' WHERE donation_id = @donId",
                { donId: donationId }
            );
            return res.json({
                success: true,
                message: "Donation request rejected."
            });
        }

        if (!riderId) {
            return res.status(400).json({
                success: false,
                message: "Please select an active rider to assign this pickup."
            });
        }

        const riderCheck = await queryDb(
            "SELECT TOP 1 user_id, full_name FROM dbo.users WHERE user_id = @riderId AND LOWER(approval_status) = 'approved' AND is_active = 1",
            { riderId: Number(riderId) }
        );

        if (riderCheck.recordset.length === 0) {
            return res.status(400).json({
                success: false,
                message: "Selected rider is not active."
            });
        }

        const busy = await isRiderBusy(Number(riderId), 0);
        if (busy) {
            return res.status(400).json({
                success: false,
                message: "This rider already has an active ride and cannot be assigned another until finished."
            });
        }

        let targetWhId = don.warehouse_id ? Number(don.warehouse_id) : null;
        if (!targetWhId && managerEmail) {
            const ctx = await getManagerContext(managerEmail);
            if (ctx && ctx.warehouse_id) {
                targetWhId = ctx.warehouse_id;
            }
        }

        if (targetWhId) {
            await queryDb(
                "UPDATE dbo.donations SET status = 'RiderAssigned', rider_id = @riderId, warehouse_id = @whId WHERE donation_id = @donId",
                {
                    riderId: Number(riderId),
                    whId: targetWhId,
                    donId: donationId
                }
            );
        } else {
            await queryDb(
                "UPDATE dbo.donations SET status = 'RiderAssigned', rider_id = @riderId WHERE donation_id = @donId",
                {
                    riderId: Number(riderId),
                    donId: donationId
                }
            );
        }

        await queryDb(
            "UPDATE dbo.donation_items SET review_status = 'approved' WHERE donation_id = @donId",
            { donId: donationId }
        );

        return res.json({
            success: true,
            message: `Donation accepted & assigned to ${riderCheck.recordset[0].full_name}!`
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/manager/warehouse/:email", async (req, res) => {
    try {
        const ctx = await getManagerContext(req.params.email);
        if (!ctx || ctx.warehouse_ids.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Warehouse not found."
            });
        }

        const donRes = await queryDb("SELECT * FROM dbo.donations");
        const itemsRes = await queryDb("SELECT * FROM dbo.donation_items ORDER BY item_id ASC");
        const invBeforeRes = await queryDb("SELECT * FROM dbo.inventory");

        const existingItemIds = new Set();
        const invBefore = invBeforeRes.recordset || [];
        for (let i = 0; i < invBefore.length; i++) {
            const srcId = Number(invBefore[i].source_item_id || 0);
            if (srcId > 0) {
                existingItemIds.add(srcId);
            }
        }

        const allDons = donRes.recordset || [];
        const allItems = itemsRes.recordset || [];

        for (let i = 0; i < allDons.length; i++) {
            const d = allDons[i];
            const st = String(d.status || "").trim().toLowerCase();
            if (st !== "delivered" && st !== "completed") {
                continue;
            }

            const hasWh = d.warehouse_id !== null && d.warehouse_id !== undefined && Number(d.warehouse_id) > 0;
            const belongsToCity = hasWh
                ? ctx.warehouse_ids.includes(Number(d.warehouse_id))
                : (ctx.city_id > 0 && Number(d.city_id) === ctx.city_id) ||
                  (ctx.city_name.length > 0 &&
                      String(d.pickup_address || "").toLowerCase().includes(ctx.city_name));

            if (!belongsToCity) {
                continue;
            }

            const targetWh = ctx.warehouse_ids.includes(Number(d.warehouse_id))
                ? Number(d.warehouse_id)
                : ctx.warehouse_id;

            for (let k = 0; k < allItems.length; k++) {
                const it = allItems[k];
                if (Number(it.donation_id) !== Number(d.donation_id)) {
                    continue;
                }

                const itemId = Number(it.item_id || 0);
                if (itemId > 0 && existingItemIds.has(itemId)) {
                    continue;
                }

                const itemMedName = String(it.medicine_name || "Medicine").trim();
                if (!itemMedName || itemMedName.includes(",")) {
                    continue;
                }

                await queryDb(
                    "INSERT INTO dbo.inventory (warehouse_id, medicine_id, source_item_id, medicine_name, quantity, expiry_date, status) VALUES (@whId, @medId, @itemId, @medName, @qty, @expDate, 'unsorted')",
                    {
                        whId: targetWh,
                        medId: it.medicine_id ? Number(it.medicine_id) : null,
                        itemId: itemId > 0 ? itemId : null,
                        medName: itemMedName,
                        qty: Number(it.quantity || 0),
                        expDate: it.expiry_date || null
                    }
                );

                if (itemId > 0) {
                    existingItemIds.add(itemId);
                }
            }
        }

        const invRes = await queryDb("SELECT * FROM dbo.inventory");
        const medsRes = await queryDb("SELECT medicine_id, name, chemical_formula, generic_name FROM dbo.medicines");

        const invRows = invRes.recordset || [];
        const meds = medsRes.recordset || [];
        const warehouseItems = [];

        for (let i = 0; i < invRows.length; i++) {
            const inv = invRows[i];
            if (!ctx.warehouse_ids.includes(Number(inv.warehouse_id))) {
                continue;
            }

            const invName = String(inv.medicine_name || "").trim();
            if (invName.includes(",")) {
                continue;
            }

            let medRow = null;
            for (let m = 0; m < meds.length; m++) {
                if (Number(meds[m].medicine_id) === Number(inv.medicine_id)) {
                    medRow = meds[m];
                    break;
                }
            }

            warehouseItems.push({
                ...inv,
                medicine_name: invName || (medRow ? medRow.name : "Medicine"),
                chemical_formula:
                    inv.chemical_formula ||
                    (medRow ? medRow.chemical_formula || medRow.generic_name : "") ||
                    ""
            });
        }

        const unsortedItems = [];
        const sortedItems = [];

        for (let i = 0; i < warehouseItems.length; i++) {
            const it = warehouseItems[i];
            const st = String(it.status || "").trim().toLowerCase();
            if (st === "unsorted") {
                unsortedItems.push(it);
            } else if (st === "sorted" || st === "verified" || st === "available") {
                sortedItems.push(it);
            }
        }

        sortedItems.sort((a, b) => {
            const fA = String(a.chemical_formula || "").toLowerCase();
            const fB = String(b.chemical_formula || "").toLowerCase();
            if (fA !== fB) {
                return fA.localeCompare(fB);
            }
            const nA = String(a.medicine_name || "").toLowerCase();
            const nB = String(b.medicine_name || "").toLowerCase();
            if (nA !== nB) {
                return nA.localeCompare(nB);
            }
            const eA = a.expiry_date ? new Date(a.expiry_date).getTime() : 9999999999999;
            const eB = b.expiry_date ? new Date(b.expiry_date).getTime() : 9999999999999;
            return eA - eB;
        });

        return res.json({
            success: true,
            warehouse_id: ctx.warehouse_id,
            sorted_items: sortedItems,
            unsorted_items: unsortedItems,
            items: warehouseItems
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/manager/orders/:email", async (req, res) => {
    try {
        const ctx = await getManagerContext(req.params.email);
        if (!ctx) {
            return res.status(404).json({
                success: false,
                message: "Manager not found."
            });
        }

        const onlyPending = String(req.query.only_pending || "").trim().toLowerCase() === "true";

        const ordRes = await queryDb("SELECT * FROM dbo.ngo_orders ORDER BY order_id DESC");
        const usersRes = await queryDb("SELECT user_id, full_name, email, phone, city_id, latitude, longitude FROM dbo.users");
        const invRes = await queryDb("SELECT warehouse_id, medicine_name, quantity, status FROM dbo.inventory");

        const orders = ordRes.recordset || [];
        const users = usersRes.recordset || [];
        const invRows = invRes.recordset || [];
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

            // If order is assigned to a warehouse (including transferred orders), show ONLY at that warehouse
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

            if (onlyPending) {
                const st = String(o.status || "pending").trim().toLowerCase();
                if (st !== "pending") {
                    continue;
                }
            }

            let rider = null;
            if (o.rider_id) {
                for (let u = 0; u < users.length; u++) {
                    if (Number(users[u].user_id) === Number(o.rider_id)) {
                        rider = users[u];
                        break;
                    }
                }
            }

            const medSummary = o.medicines_summary || "Medicine Request";
            const reqQty = Number(o.total_quantity || o.package_count || 0);
            const currentWhIds = o.warehouse_id ? [Number(o.warehouse_id)] : ctx.warehouse_ids;
            const availQty = sumReadyStock(invRows, currentWhIds, medSummary);
            const hasSufficientStock = availQty >= reqQty;

            const returnedByDispatcher =
                String(o.status || "pending").trim().toLowerCase() === "pending" &&
                o.dispatcher_id !== null &&
                o.dispatcher_id !== undefined;
            const isShortStock = returnedByDispatcher || !hasSufficientStock;

            const originLat = o.latitude !== null && o.latitude !== undefined ? o.latitude : (ngoUser ? ngoUser.latitude : null);
            const originLng = o.longitude !== null && o.longitude !== undefined ? o.longitude : (ngoUser ? ngoUser.longitude : null);

            const nearestCandidate = await findNearestWarehouse(
                o.warehouse_id || ctx.warehouse_id,
                ctx.city_name,
                originLat,
                originLng,
                medSummary,
                reqQty
            );

            mappedOrders.push({
                request_id: o.order_id,
                order_code: o.order_code || `#NGO-${o.order_id}`,
                ngo_name: o.ngo_name || (ngoUser ? ngoUser.full_name : "NGO #" + (ngoId || "")),
                ngo_phone: ngoUser ? ngoUser.phone : "",
                rider_id: o.rider_id || null,
                rider_name: rider ? rider.full_name : null,
                medicine_name: medSummary,
                quantity: reqQty,
                available_qty: availQty,
                can_accept: hasSufficientStock,
                is_short_stock: isShortStock,
                returned_by_dispatcher: returnedByDispatcher,
                nearest_warehouse_id: nearestCandidate ? nearestCandidate.warehouse_id : null,
                nearest_warehouse_name: nearestCandidate ? nearestCandidate.city_name : null,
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
});

router.post("/manager/order-action", async (req, res) => {
    const requestId = Number(req.body.request_id || req.body.order_id);
    const norm = String(req.body.status || req.body.action || "").trim().toLowerCase();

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
            norm === "transfer" ||
            norm === "transfer_nearest" ||
            norm === "transfer_to_nearest_warehouse"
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
            const nearest = await findNearestWarehouse(
                ord.warehouse_id,
                currentCityName,
                originLat,
                originLng,
                ord.medicines_summary,
                reqQty
            );

            if (!nearest) {
                return res.status(400).json({
                    success: false,
                    message: "No other warehouse found to transfer this order."
                });
            }

            await queryDb(
                "UPDATE dbo.ngo_orders SET warehouse_id = @toWhId, city = @toCity, status = 'pending', rider_id = NULL, dispatcher_id = NULL WHERE order_id = @orderId",
                {
                    toWhId: nearest.warehouse_id,
                    toCity: nearest.city_name,
                    orderId: requestId
                }
            );

            if (ord.warehouse_id && Number(ord.warehouse_id) !== Number(nearest.warehouse_id)) {
                await queryDb(
                    "INSERT INTO dbo.stock_transfers (from_warehouse_id, to_warehouse_id, order_id, medicine_name, quantity, from_city, to_city, status) VALUES (@fromWh, @toWh, @orderId, @medName, @qty, @fromCity, @toCity, 'requested')",
                    {
                        fromWh: Number(ord.warehouse_id),
                        toWh: Number(nearest.warehouse_id),
                        orderId: requestId,
                        medName: ord.medicines_summary || "Medicine Request",
                        qty: reqQty,
                        fromCity: currentCityName,
                        toCity: nearest.city_name
                    }
                );
            }

            return res.json({
                success: true,
                transferred_to_warehouse_id: nearest.warehouse_id,
                transferred_to_city: nearest.city_name,
                message: `Order transferred to nearest warehouse in ${nearest.city_name}!`
            });
        }

        if (
            norm === "approved" ||
            norm === "assign" ||
            norm === "riderassigned" ||
            norm === "stock_verified"
        ) {
            // Block approval if this warehouse does not have enough ready stock
            const invRes = await queryDb(
                "SELECT warehouse_id, medicine_name, quantity, status FROM dbo.inventory"
            );
            const invRows = invRes.recordset || [];
            const reqQty = Number(ord.total_quantity || ord.package_count || 0);
            const targetWhIds = ord.warehouse_id ? [Number(ord.warehouse_id)] : [];
            const availQty = sumReadyStock(invRows, targetWhIds, ord.medicines_summary || "");

            if (reqQty > 0 && availQty < reqQty) {
                return res.status(400).json({
                    success: false,
                    message: `Insufficient stock in warehouse (Available: ${availQty}, Required: ${reqQty}). Cannot accept order.`
                });
            }

            await queryDb(
                "UPDATE dbo.ngo_orders SET status = 'stock_verified', dispatcher_id = NULL WHERE order_id = @orderId",
                { orderId: requestId }
            );

            return res.json({
                success: true,
                status: "stock_verified",
                message: "NGO Order approved and sent to warehouse!"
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

router.post("/manager/assign-rider", async (req, res) => {
    const orderId = Number(req.body.order_id || req.body.request_id || 0);
    const riderId = Number(req.body.rider_id || 0);

    if (!orderId || !riderId) {
        return res.status(400).json({
            success: false,
            message: "order_id and rider_id are required."
        });
    }

    try {
        const ordRes = await queryDb(
            "SELECT TOP 1 order_id FROM dbo.ngo_orders WHERE order_id = @orderId",
            { orderId: orderId }
        );

        if (ordRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "NGO order not found."
            });
        }

        const riderRes = await queryDb(
            "SELECT TOP 1 user_id, full_name FROM dbo.users WHERE user_id = @riderId AND LOWER(approval_status) = 'approved' AND is_active = 1",
            { riderId: riderId }
        );

        if (riderRes.recordset.length === 0) {
            return res.status(400).json({
                success: false,
                message: "Selected rider is not active."
            });
        }

        const busy = await isRiderBusy(riderId, orderId);
        if (busy) {
            return res.status(400).json({
                success: false,
                message: "This rider already has an active ride and cannot be assigned another until finished."
            });
        }

        const riderName = riderRes.recordset[0].full_name || "Rider";

        await queryDb(
            "UPDATE dbo.ngo_orders SET rider_id = @riderId, rider_name = @riderName, status = 'en_route' WHERE order_id = @orderId",
            {
                riderId: riderId,
                riderName: riderName,
                orderId: orderId
            }
        );

        return res.json({
            success: true,
            message: "Rider " + riderName + " assigned to order!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/manager/staff/:email/:roleName", async (req, res) => {
    try {
        const ctx = await getManagerContext(req.params.email);
        if (!ctx) {
            return res.status(404).json({
                success: false,
                message: "Manager not found."
            });
        }

        const targetRole = String(req.params.roleName || "").trim().toLowerCase();
        const roleRes = await queryDb(
            "SELECT TOP 1 role_id FROM dbo.roles WHERE LOWER(LTRIM(RTRIM(role_name))) = @roleName",
            { roleName: targetRole }
        );

        if (roleRes.recordset.length === 0) {
            return res.json({
                success: true,
                staff: []
            });
        }

        const roleId = Number(roleRes.recordset[0].role_id);
        const usersRes = await queryDb(
            "SELECT user_id, full_name, email, phone, approval_status, is_active FROM dbo.users WHERE city_id = @cityId AND role_id = @roleId AND LOWER(approval_status) = 'approved'",
            { cityId: ctx.city_id, roleId: roleId }
        );

        return res.json({
            success: true,
            staff: usersRes.recordset || []
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/manager/staff-toggle", async (req, res) => {
    const userId = Number(req.body.user_id);
    const isActive = req.body.is_active ? 1 : 0;

    try {
        await queryDb(
            "UPDATE dbo.users SET is_active = @isActive WHERE user_id = @userId",
            { isActive: isActive, userId: userId }
        );

        return res.json({
            success: true,
            message: isActive ? "Staff activated!" : "Staff deactivated!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/manager/staff-remove", async (req, res) => {
    const userId = Number(req.body.user_id);

    try {
        await queryDb(
            "UPDATE dbo.users SET approval_status = 'rejected', is_active = 0 WHERE user_id = @userId",
            { userId: userId }
        );

        return res.json({
            success: true,
            message: "Staff member removed!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/manager/staff-requests/:email", async (req, res) => {
    try {
        const ctx = await getManagerContext(req.params.email);
        if (!ctx) {
            return res.status(404).json({
                success: false,
                message: "Manager not found."
            });
        }

        const rolesRes = await queryDb("SELECT role_id, role_name FROM dbo.roles");
        const usersRes = await queryDb(
            "SELECT user_id, full_name, email, phone, role_id, approval_status FROM dbo.users WHERE city_id = @cityId AND LOWER(approval_status) = 'pending'",
            { cityId: ctx.city_id }
        );

        const roles = rolesRes.recordset || [];
        const users = usersRes.recordset || [];
        const requests = [];

        for (let i = 0; i < users.length; i++) {
            const u = users[i];
            let roleName = "Staff";
            for (let r = 0; r < roles.length; r++) {
                if (Number(roles[r].role_id) === Number(u.role_id)) {
                    roleName = roles[r].role_name;
                    break;
                }
            }

            const roleLower = String(roleName).trim().toLowerCase();
            if (
                roleLower === "manager" ||
                roleLower === "warehouse manager" ||
                roleLower === "supervisor" ||
                roleLower === "admin"
            ) {
                continue;
            }

            requests.push({
                user_id: u.user_id,
                full_name: u.full_name,
                email: u.email,
                phone: u.phone,
                role_name: roleName
            });
        }

        return res.json({
            success: true,
            requests: requests
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/manager/staff-request-action", async (req, res) => {
    const userId = Number(req.body.user_id);
    const isApproved = String(req.body.action || "").trim().toLowerCase() === "approved";

    try {
        if (isApproved) {
            await queryDb(
                "UPDATE dbo.users SET approval_status = 'approved', is_active = 1 WHERE user_id = @userId",
                { userId: userId }
            );
        } else {
            await queryDb(
                "UPDATE dbo.users SET approval_status = 'rejected', is_active = 0 WHERE user_id = @userId",
                { userId: userId }
            );
        }

        return res.json({
            success: true,
            message: isApproved ? "Request approved!" : "Request rejected!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;