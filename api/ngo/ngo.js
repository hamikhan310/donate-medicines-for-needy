const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

function calcDistanceKm(lat1, lon1, lat2, lon2) {
    if (
        lat1 === null ||
        lat1 === undefined ||
        lon1 === null ||
        lon1 === undefined ||
        lat2 === null ||
        lat2 === undefined ||
        lon2 === null ||
        lon2 === undefined
    ) {
        return 999999;
    }

    const nLat1 = Number(lat1);
    const nLon1 = Number(lon1);
    const nLat2 = Number(lat2);
    const nLon2 = Number(lon2);

    if (
        Number.isNaN(nLat1) ||
        Number.isNaN(nLon1) ||
        Number.isNaN(nLat2) ||
        Number.isNaN(nLon2)
    ) {
        return 999999;
    }

    const toRad = (deg) => (deg * Math.PI) / 180;
    const earthRadiusKm = 6371;
    const dLat = toRad(nLat2 - nLat1);
    const dLon = toRad(nLon2 - nLon1);

    const a =
        Math.sin(dLat / 2) * Math.sin(dLat / 2) +
        Math.cos(toRad(nLat1)) *
            Math.cos(toRad(nLat2)) *
            Math.sin(dLon / 2) *
            Math.sin(dLon / 2);

    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return earthRadiusKm * c;
}

async function getWarehouseForCity(cityId) {
    if (cityId) {
        const whRes = await queryDb(
            "SELECT TOP 1 w.warehouse_id, w.city_id, c.name AS city_name FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id WHERE w.city_id = @cityId",
            { cityId: Number(cityId) }
        );

        if (whRes.recordset.length > 0) {
            return {
                warehouse_id: Number(whRes.recordset[0].warehouse_id),
                city_id: Number(whRes.recordset[0].city_id),
                city_name: String(whRes.recordset[0].city_name || "").trim()
            };
        }

        const insRes = await queryDb(
            "INSERT INTO dbo.warehouses (city_id) OUTPUT INSERTED.warehouse_id VALUES (@cityId)",
            { cityId: Number(cityId) }
        );

        if (insRes.recordset.length > 0) {
            return {
                warehouse_id: Number(insRes.recordset[0].warehouse_id),
                city_id: Number(cityId),
                city_name: ""
            };
        }
    }

    const fallbackRes = await queryDb(
        "SELECT TOP 1 w.warehouse_id, w.city_id, c.name AS city_name FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id ORDER BY w.warehouse_id ASC"
    );

    if (fallbackRes.recordset.length > 0) {
        return {
            warehouse_id: Number(fallbackRes.recordset[0].warehouse_id),
            city_id: Number(fallbackRes.recordset[0].city_id || 0),
            city_name: String(fallbackRes.recordset[0].city_name || "").trim()
        };
    }

    return null;
}

async function getSortedStockQty(warehouseId, medicineName) {
    if (!warehouseId) {
        return 0;
    }

    const invRes = await queryDb(
        "SELECT medicine_name, quantity, status FROM dbo.inventory WHERE warehouse_id = @whId",
        { whId: Number(warehouseId) }
    );

    const medLower = String(medicineName || "").trim().toLowerCase();
    const rows = invRes.recordset || [];
    let total = 0;

    for (let i = 0; i < rows.length; i++) {
        const row = rows[i];
        const st = String(row.status || "").trim().toLowerCase();
        const isReady = st === "sorted" || st === "verified" || st === "available";
        const invMed = String(row.medicine_name || "").trim().toLowerCase();

        if (isReady && medLower && invMed.includes(medLower)) {
            total = total + (Number(row.quantity) || 0);
        }
    }

    return total;
}

async function findNearestWarehouse(currentWarehouseId, originLat, originLng, items) {
    const whRes = await queryDb(
        "SELECT w.warehouse_id, w.city_id, w.manager_id, c.name AS city_name, m.latitude AS mgr_lat, m.longitude AS mgr_lng FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id LEFT JOIN dbo.users m ON w.manager_id = m.user_id"
    );
    const invRes = await queryDb(
        "SELECT warehouse_id, medicine_name, quantity, status FROM dbo.inventory"
    );

    const allWh = whRes.recordset || [];
    const allInv = invRes.recordset || [];
    const candidates = [];

    for (let i = 0; i < allWh.length; i++) {
        const w = allWh[i];
        const wid = Number(w.warehouse_id);

        if (wid === Number(currentWarehouseId)) {
            continue;
        }

        let hasAllItems = true;
        let totalMatchingQty = 0;

        for (let j = 0; j < items.length; j++) {
            const item = items[j];
            const medLower = String(item.medicine_name || "").trim().toLowerCase();
            const reqQty = Number(item.quantity) || 0;
            let avail = 0;

            for (let k = 0; k < allInv.length; k++) {
                const invRow = allInv[k];
                const st = String(invRow.status || "").trim().toLowerCase();
                const isReady = st === "sorted" || st === "verified" || st === "available";
                const invMed = String(invRow.medicine_name || "").trim().toLowerCase();

                if (
                    isReady &&
                    Number(invRow.warehouse_id) === wid &&
                    medLower &&
                    invMed.includes(medLower)
                ) {
                    avail = avail + (Number(invRow.quantity) || 0);
                }
            }

            totalMatchingQty = totalMatchingQty + avail;
            if (avail < reqQty) {
                hasAllItems = false;
            }
        }

        if (hasAllItems || totalMatchingQty > 0) {
            const dist = calcDistanceKm(originLat, originLng, w.mgr_lat, w.mgr_lng);
            candidates.push({
                warehouse_id: wid,
                city_id: Number(w.city_id || 0),
                city_name: String(w.city_name || "").trim(),
                has_all_items: hasAllItems,
                total_matching_qty: totalMatchingQty,
                distance_km: dist
            });
        }
    }

    candidates.sort((a, b) => {
        if (a.has_all_items !== b.has_all_items) {
            return a.has_all_items ? -1 : 1;
        }
        if (a.distance_km !== b.distance_km) {
            return a.distance_km - b.distance_km;
        }
        return b.total_matching_qty - a.total_matching_qty;
    });

    return candidates.length > 0 ? candidates[0] : null;
}

router.get("/ngo/saved-location", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();
    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Email is required."
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.user_id, u.city_id, u.address, u.latitude, u.longitude, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "NGO account not found."
            });
        }

        const u = userRes.recordset[0];
        return res.status(200).json({
            success: true,
            address: u.address || "",
            latitude: u.latitude !== null && u.latitude !== undefined ? Number(u.latitude) : null,
            longitude: u.longitude !== null && u.longitude !== undefined ? Number(u.longitude) : null,
            city_id: u.city_id || null,
            city_name: u.city_name || ""
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/ngo/dashboard", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        let ngoName = "ABC Welfare Trust";
        let ngoPhone = "+92 300 1234567";
        let ngoCity = "Lahore";

        if (email) {
            const uRes = await queryDb(
                "SELECT TOP 1 u.full_name, u.phone, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
                { email: email }
            );
            if (uRes.recordset.length > 0) {
                ngoName = uRes.recordset[0].full_name || ngoName;
                ngoPhone = uRes.recordset[0].phone || ngoPhone;
                ngoCity = uRes.recordset[0].city_name || ngoCity;
            }
        }

        let ordersRes;
        if (email) {
            ordersRes = await queryDb(
                "SELECT * FROM dbo.ngo_orders WHERE LOWER(ngo_email) = @email ORDER BY order_id DESC",
                { email: email }
            );
        } else {
            ordersRes = await queryDb(
                "SELECT * FROM dbo.ngo_orders ORDER BY order_id DESC"
            );
        }

        const orders = ordersRes.recordset || [];
        let pendingCount = 0;
        let deliveredCount = 0;
        let inTransitCount = 0;

        for (let i = 0; i < orders.length; i++) {
            const st = String(orders[i].status || "").toLowerCase();
            if (st === "delivered") {
                deliveredCount = deliveredCount + 1;
            } else if (
                st === "in transit" ||
                st === "dispatched" ||
                st === "riderassigned" ||
                st === "packed" ||
                st === "van prepared" ||
                st === "van_prepared" ||
                st === "en_route"
            ) {
                inTransitCount = inTransitCount + 1;
            } else {
                pendingCount = pendingCount + 1;
            }
        }

        return res.status(200).json({
            success: true,
            ngo: {
                name: ngoName,
                email: email,
                phone: ngoPhone,
                city: ngoCity
            },
            stats: {
                my_orders: orders.length,
                pending: pendingCount,
                delivered: deliveredCount,
                in_transit: inTransitCount
            },
            orders: orders
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/ngo/requisition", async (req, res) => {
    const email = String(req.body.email || "ngo@trust.org").trim().toLowerCase();
    const ngoName = req.body.ngo_name || "ABC Welfare Trust";
    const items = Array.isArray(req.body.items) ? req.body.items : [];
    const medicinesSummaryInput = req.body.medicines_summary;
    const reason = String(req.body.reason || "").trim();
    const deliveryAddressInput = req.body.delivery_address;
    const latitudeInput = req.body.latitude;
    const longitudeInput = req.body.longitude;

    try {
        if (!reason) {
            return res.status(400).json({
                success: false,
                message: "Reason is mandatory."
            });
        }

        let totalQty = 0;
        const summaryParts = [];

        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            const qty = Number(it.quantity) || 0;
            const medName = String(it.medicine_name || "Medicine").trim();
            const unit = String(it.unit || "units").trim();
            totalQty = totalQty + qty;
            summaryParts.push(`${medName} (${qty} ${unit})`);
        }

        const finalSummary = String(medicinesSummaryInput || summaryParts.join(", ") || "").trim();
        if (!finalSummary) {
            return res.status(400).json({
                success: false,
                message: "Please select at least one medicine."
            });
        }

        let ngoUserId = null;
        let resolvedCity = "";
        let resolvedProvince = "";
        let resolvedCityId = null;
        let fallbackAddress = "";
        let fallbackLat = null;
        let fallbackLng = null;

        const userRes = await queryDb(
            "SELECT TOP 1 user_id, city_id, address, latitude, longitude FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );

        if (userRes.recordset.length > 0) {
            const u = userRes.recordset[0];
            ngoUserId = u.user_id;
            resolvedCityId = u.city_id || null;
            fallbackAddress = u.address || "";
            fallbackLat = u.latitude !== null && u.latitude !== undefined ? Number(u.latitude) : null;
            fallbackLng = u.longitude !== null && u.longitude !== undefined ? Number(u.longitude) : null;

            if (resolvedCityId) {
                const cityRes = await queryDb(
                    "SELECT TOP 1 name, province_name FROM dbo.cities WHERE city_id = @cityId",
                    { cityId: Number(resolvedCityId) }
                );
                if (cityRes.recordset.length > 0) {
                    resolvedCity = cityRes.recordset[0].name || "";
                    resolvedProvince = cityRes.recordset[0].province_name || "";
                }
            }
        }

        const localWh = await getWarehouseForCity(resolvedCityId);
        let targetWarehouseId = localWh ? localWh.warehouse_id : null;
        let targetCityName = resolvedCity;
        let orderStatus = "pending";
        let finalReason = reason;
        let transferNote = "";

        const finalAddress = String(deliveryAddressInput || fallbackAddress || "").trim();
        const finalLat =
            latitudeInput !== null && latitudeInput !== undefined
                ? Number(latitudeInput)
                : fallbackLat;
        const finalLng =
            longitudeInput !== null && longitudeInput !== undefined
                ? Number(longitudeInput)
                : fallbackLng;

        const shortageDetails = [];
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            const medName = String(item.medicine_name || "").trim();
            const reqQty = Number(item.quantity) || 0;
            const availQty = await getSortedStockQty(targetWarehouseId, medName);
            if (availQty < reqQty) {
                shortageDetails.push(`${medName}: available ${availQty}/${reqQty}`);
            }
        }

        if (shortageDetails.length > 0 && items.length > 0) {
            const nearestWh = await findNearestWarehouse(
                targetWarehouseId,
                finalLat,
                finalLng,
                items
            );

            if (nearestWh) {
                const fromWhId = targetWarehouseId;
                const fromCity = resolvedCity || "Local Warehouse";
                targetWarehouseId = nearestWh.warehouse_id;
                targetCityName = nearestWh.city_name || targetCityName;
                orderStatus = "pending";
                transferNote = `Transferred from ${fromCity} to nearest warehouse in ${nearestWh.city_name || "Warehouse #" + nearestWh.warehouse_id} due to stock shortage (${shortageDetails.join(", ")}).`;
                finalReason = `${reason} [${transferNote}]`;

                if (fromWhId && targetWarehouseId && fromWhId !== targetWarehouseId) {
                    await queryDb(
                        "INSERT INTO dbo.stock_transfers (from_warehouse_id, to_warehouse_id, medicine_name, quantity, from_city, to_city, status) VALUES (@fromWh, @toWh, @medName, @qty, @fromCity, @toCity, 'requested')",
                        {
                            fromWh: Number(fromWhId),
                            toWh: Number(targetWarehouseId),
                            medName: finalSummary,
                            qty: totalQty || 1,
                            fromCity: fromCity,
                            toCity: targetCityName
                        }
                    );
                }
            }
        }

        const orderCode = "#NGO" + Math.floor(200 + Math.random() * 800);

        const insRes = await queryDb(
            "INSERT INTO dbo.ngo_orders (order_code, ngo_user_id, ngo_email, ngo_name, warehouse_id, province, city, medicines_summary, total_quantity, package_count, urgency, reason, delivery_address, latitude, longitude, status) OUTPUT INSERTED.order_id VALUES (@code, @ngoUserId, @email, @ngoName, @whId, @province, @city, @meds, @totalQty, @pkgCount, 'Normal', @reason, @address, @lat, @lng, @status)",
            {
                code: orderCode,
                ngoUserId: ngoUserId,
                email: email,
                ngoName: ngoName,
                whId: targetWarehouseId,
                province: resolvedProvince,
                city: targetCityName,
                meds: finalSummary,
                totalQty: totalQty || 1,
                pkgCount: totalQty || 1,
                reason: finalReason,
                address: finalAddress,
                lat: finalLat,
                lng: finalLng,
                status: orderStatus
            }
        );

        const createdOrderId = insRes.recordset[0] ? Number(insRes.recordset[0].order_id) : null;

        if (createdOrderId) {
            for (let i = 0; i < items.length; i++) {
                const it = items[i];
                const medId = Number(it.medicine_id) || 0;
                const reqQty = Number(it.quantity) || 0;
                if (medId > 0 && reqQty > 0) {
                    await queryDb(
                        "INSERT INTO dbo.ngo_order_items (order_id, medicine_id, quantity_requested, quantity_given) VALUES (@orderId, @medId, @reqQty, 0)",
                        {
                            orderId: createdOrderId,
                            medId: medId,
                            reqQty: reqQty
                        }
                    );
                }
            }
        }

        const latestRes = await queryDb(
            "SELECT TOP 1 * FROM dbo.ngo_orders WHERE order_code = @code ORDER BY order_id DESC",
            { code: orderCode }
        );

        return res.status(200).json({
            success: true,
            transferred: Boolean(transferNote),
            transfer_note: transferNote,
            message: transferNote
                ? `Requisition submitted and ${transferNote}`
                : "Requisition submitted successfully!",
            order: latestRes.recordset[0] || {
                order_code: orderCode,
                ngo_name: ngoName,
                city: targetCityName,
                medicines_summary: finalSummary,
                reason: finalReason,
                delivery_address: finalAddress,
                latitude: finalLat,
                longitude: finalLng,
                status: orderStatus
            }
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/ngo-profile", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.full_name, u.email, u.phone, u.created_at, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "NGO account not found."
            });
        }

        const u = userRes.recordset[0];
        const oRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.ngo_orders WHERE LOWER(ngo_email) = @email",
            { email: email }
        );

        let memberSince = "N/A";
        if (u.created_at) {
            memberSince = new Date(u.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        return res.status(200).json({
            success: true,
            full_name: u.full_name || "NGO Organization",
            email: u.email || "",
            phone: u.phone || "N/A",
            city: u.city_name || "N/A",
            member_since: memberSince,
            role: "NGO",
            stat_label: "Total Orders",
            stat_value: `${oRes.recordset[0]?.cnt || 0} orders`
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;