const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

function splitMedicineChecklistItems(summaryText, totalQty, code, unit = "units") {
    const raw = String(summaryText || "Medicine").trim();
    if (!raw) {
        return [
            {
                medicine_name: "Medicine",
                quantity: Number(totalQty || 0),
                unit: unit,
                code: code
            }
        ];
    }

    const normalized = raw.replace(/\s*\+\s*Same-Formula Alt:\s*/gi, ", ");
    const parts = normalized
        .split(",")
        .map((p) => p.trim())
        .filter((p) => p.length > 0);

    if (parts.length <= 1) {
        return [
            {
                medicine_name: raw,
                quantity: Number(totalQty || 0),
                unit: unit,
                code: code
            }
        ];
    }

    return parts.map((part, idx) => {
        const qtyMatch = part.match(/\((\d+)\s*units?\)/i);
        const parsedQty = qtyMatch
            ? Number(qtyMatch[1])
            : (idx === 0 ? Number(totalQty || 0) : 0);
        return {
            medicine_name: part,
            quantity: parsedQty,
            unit: unit,
            code: code
        };
    });
}

function groupSamePartyActiveTasks(rows) {
    const grouped = [];
    const indexByKey = {};

    for (const row of rows) {
        if (row.status === "delivered") {
            grouped.push(row);
            continue;
        }

        const cleanName = String(row.donor_name || "")
            .trim()
            .toLowerCase()
            .replace(/\s+/g, " ");
        const cleanAddr = String(row.address || "")
            .trim()
            .toLowerCase()
            .replace(/\s+/g, " ");

        const partyKey =
            row.party_id && Number(row.party_id) > 0
                ? `id_${Number(row.party_id)}`
                : `name_${cleanName}__addr_${cleanAddr}`;

        const key = `${row.task_type}__${partyKey}`;

        if (indexByKey[key] === undefined) {
            indexByKey[key] = grouped.length;
            grouped.push({
                ...row,
                donation_ids: row.donation_id ? [Number(row.donation_id)] : [],
                order_ids: row.order_id ? [Number(row.order_id)] : [],
                items: [...(row.items || [])]
            });
        } else {
            const target = grouped[indexByKey[key]];

            if (row.donation_id && !target.donation_ids.includes(Number(row.donation_id))) {
                target.donation_ids.push(Number(row.donation_id));
            }
            if (row.order_id && !target.order_ids.includes(Number(row.order_id))) {
                target.order_ids.push(Number(row.order_id));
            }

            if (target.status === "picked_up" || row.status === "picked_up") {
                target.status = "picked_up";
            }

            target.quantity = Number(target.quantity || 0) + Number(row.quantity || 0);

            if (!target.medicine_name.toLowerCase().includes(String(row.medicine_name || "").toLowerCase())) {
                target.medicine_name = `${target.medicine_name}, ${row.medicine_name}`;
            }
            if (!String(target.code || "").includes(String(row.code || ""))) {
                target.code = `${target.code}, ${row.code}`;
            }

            for (const it of row.items || []) {
                target.items.push(it);
            }
        }
    }

    return grouped;
}

router.get("/rider/portal", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        let rider = null;
        if (email) {
            const uRes = await queryDb(
                "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.city_id, u.is_available, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
                { email: email }
            );
            if (uRes.recordset.length > 0) {
                rider = uRes.recordset[0];
            }
        }

        let donRes;
        let ordRes;

        if (rider) {
            const riderId = Number(rider.user_id);
            donRes = await queryDb(
                "SELECT d.donation_id, d.donor_id, d.warehouse_id, d.medicine_name, d.quantity, d.pickup_address, d.pickup_lat, d.pickup_lng, d.notes, d.status, u.full_name AS donor_name, u.phone AS donor_phone FROM dbo.donations d LEFT JOIN dbo.users u ON d.donor_id = u.user_id WHERE d.rider_id = @riderId ORDER BY d.donation_id DESC",
                { riderId: riderId }
            );
            ordRes = await queryDb(
                "SELECT o.order_id, o.order_code, o.ngo_user_id, o.warehouse_id, o.ngo_name, o.medicines_summary, o.total_quantity, o.delivery_address, o.latitude, o.longitude, o.status, u.phone AS ngo_phone FROM dbo.ngo_orders o LEFT JOIN dbo.users u ON o.ngo_user_id = u.user_id WHERE o.rider_id = @riderId ORDER BY o.order_id DESC",
                { riderId: riderId }
            );
        } else {
            donRes = await queryDb(
                "SELECT d.donation_id, d.donor_id, d.warehouse_id, d.medicine_name, d.quantity, d.pickup_address, d.pickup_lat, d.pickup_lng, d.notes, d.status, u.full_name AS donor_name, u.phone AS donor_phone FROM dbo.donations d LEFT JOIN dbo.users u ON d.donor_id = u.user_id ORDER BY d.donation_id DESC"
            );
            ordRes = await queryDb(
                "SELECT o.order_id, o.order_code, o.ngo_user_id, o.warehouse_id, o.ngo_name, o.medicines_summary, o.total_quantity, o.delivery_address, o.latitude, o.longitude, o.status, u.phone AS ngo_phone FROM dbo.ngo_orders o LEFT JOIN dbo.users u ON o.ngo_user_id = u.user_id ORDER BY o.order_id DESC"
            );
        }

        const whRes = await queryDb(
            "SELECT w.warehouse_id, w.city_id, w.latitude, w.longitude, c.name AS city_name FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id"
        );
        const warehouses = whRes.recordset || [];

        const rawPickups = [];
        const rawDeliveries = [];

        const dons = donRes.recordset || [];
        for (let i = 0; i < dons.length; i++) {
            const d = dons[i];
            const st = String(d.status || "").trim().toLowerCase();
            if (st === "rejected" || st === "cancelled") continue;

            const isCompleted = st === "delivered" || st === "completed";
            const isPicked =
                isCompleted ||
                st === "pickedup" ||
                st === "picked_up" ||
                st === "collected";

            let whName = "City Warehouse";
            let whLat = null;
            let whLng = null;
            for (let w = 0; w < warehouses.length; w++) {
                if (Number(warehouses[w].warehouse_id) === Number(d.warehouse_id || 0)) {
                    whName = warehouses[w].city_name
                        ? "Warehouse " + warehouses[w].city_name
                        : "Warehouse #" + warehouses[w].warehouse_id;
                    whLat = warehouses[w].latitude;
                    whLng = warehouses[w].longitude;
                    break;
                }
            }

            if (whName === "City Warehouse" && rider && rider.city_name) {
                whName = "Warehouse " + rider.city_name;
            }

            const code = "#D" + d.donation_id;
            const medName = d.medicine_name || "Medicine";
            const qty = Number(d.quantity || 0);

            const row = {
                task_type: "donation",
                party_id: Number(d.donor_id || 0),
                record_id: d.donation_id,
                donation_id: d.donation_id,
                donation_ids: [Number(d.donation_id)],
                code: code,
                medicine_name: medName,
                quantity: qty,
                unit: "units",
                items: splitMedicineChecklistItems(medName, qty, code, "units"),
                address: d.pickup_address || "",
                pickup_lat: d.pickup_lat,
                pickup_lng: d.pickup_lng,
                warehouse_name: whName,
                warehouse_address: whName,
                warehouse_lat: whLat,
                warehouse_lng: whLng,
                notes: d.notes || "",
                donor_name: d.donor_name || "Donor",
                donor_phone: d.donor_phone || "",
                status: isCompleted ? "delivered" : (isPicked ? "picked_up" : "assigned"),
                raw_status: d.status || "RiderAssigned"
            };

            if (isCompleted) {
                rawDeliveries.push(row);
            } else {
                rawPickups.push(row);
            }
        }

        const ords = ordRes.recordset || [];
        for (let i = 0; i < ords.length; i++) {
            const o = ords[i];
            const st = String(o.status || "").trim().toLowerCase();
            if (st === "rejected" || st === "cancelled") continue;

            const isCompleted = st === "delivered" || st === "completed";
            const isPickedFromWarehouse =
                isCompleted ||
                st === "picked_up" ||
                st === "pickedup" ||
                st === "collected";

            let whName = "City Warehouse";
            let whLat = null;
            let whLng = null;
            for (let w = 0; w < warehouses.length; w++) {
                if (Number(warehouses[w].warehouse_id) === Number(o.warehouse_id || 0)) {
                    whName = warehouses[w].city_name
                        ? "Warehouse " + warehouses[w].city_name
                        : "Warehouse #" + warehouses[w].warehouse_id;
                    whLat = warehouses[w].latitude;
                    whLng = warehouses[w].longitude;
                    break;
                }
            }

            if (whName === "City Warehouse" && rider && rider.city_name) {
                whName = "Warehouse " + rider.city_name;
            }

            const code = o.order_code || "#NGO-" + o.order_id;
            const medSummary = o.medicines_summary || "Medicine Request";
            const qty = Number(o.total_quantity || 0);

            const row = {
                task_type: "ngo_order",
                party_id: Number(o.ngo_user_id || 0),
                record_id: o.order_id,
                order_id: o.order_id,
                order_ids: [Number(o.order_id)],
                code: code,
                medicine_name: medSummary,
                quantity: qty,
                unit: "units",
                items: splitMedicineChecklistItems(medSummary, qty, code, "units"),
                address: o.delivery_address || "",
                warehouse_name: whName,
                warehouse_address: whName,
                warehouse_lat: whLat,
                warehouse_lng: whLng,
                pickup_lat: o.latitude,
                pickup_lng: o.longitude,
                notes: "",
                donor_name: o.ngo_name || "NGO",
                donor_phone: o.ngo_phone || "",
                status: isCompleted ? "delivered" : (isPickedFromWarehouse ? "picked_up" : "assigned"),
                raw_status: o.status || "rider_assigned"
            };

            if (isCompleted) {
                rawDeliveries.push(row);
            } else {
                rawPickups.push(row);
            }
        }

        const pickupsList = groupSamePartyActiveTasks(rawPickups);

        return res.status(200).json({
            success: true,
            rider: rider,
            pickups: pickupsList,
            deliveries: rawDeliveries
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/rider/availability", async (req, res) => {
    const email = String(req.body.email || "").trim().toLowerCase();
    const isAvailable = req.body.is_available ? 1 : 0;

    try {
        await queryDb(
            "UPDATE dbo.users SET is_available = @avail WHERE LOWER(email) = @email",
            {
                avail: isAvailable,
                email: email
            }
        );

        return res.status(200).json({
            success: true,
            message: isAvailable ? "Rider is now available." : "Rider is now unavailable."
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;