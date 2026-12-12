const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/rider/dashboard", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Rider email is required."
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.city_id, u.vehicle_type, u.vehicle_no, u.availability_slot, u.is_available, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Rider not found."
            });
        }

        const rider = userRes.recordset[0];
        const riderId = Number(rider.user_id);
        const riderCity = rider.city_name || "City";

        const donRes = await queryDb(
            "SELECT d.donation_id, d.medicine_name, d.quantity, d.pickup_address, d.pickup_date, d.pickup_lat, d.pickup_lng, d.notes, d.status, d.created_at, u.full_name AS donor_name, u.phone AS donor_phone, w.address AS warehouse_address, w.map_address AS warehouse_map_address, w.latitude AS warehouse_lat, w.longitude AS warehouse_lng, wc.name AS wh_city_name FROM dbo.donations d LEFT JOIN dbo.users u ON d.donor_id = u.user_id LEFT JOIN dbo.warehouses w ON d.warehouse_id = w.warehouse_id LEFT JOIN dbo.cities wc ON w.city_id = wc.city_id WHERE d.rider_id = @riderId ORDER BY d.donation_id DESC",
            { riderId: riderId }
        );

        const donItemsRes = await queryDb(
            "SELECT di.item_id, di.donation_id, di.medicine_id, di.medicine_name, di.medicine_category, di.quantity, di.unit, di.expiry_date, di.batch_no, di.pack_condition, di.is_collected, m.name AS med_name, m.generic_name, m.chemical_formula FROM dbo.donation_items di INNER JOIN dbo.donations d ON di.donation_id = d.donation_id LEFT JOIN dbo.medicines m ON di.medicine_id = m.medicine_id WHERE d.rider_id = @riderId ORDER BY di.item_id ASC",
            { riderId: riderId }
        );

        const itemsByDonation = {};
        const dItemRows = donItemsRes.recordset || [];
        for (let i = 0; i < dItemRows.length; i++) {
            const it = dItemRows[i];
            const dId = Number(it.donation_id);
            if (!itemsByDonation[dId]) {
                itemsByDonation[dId] = [];
            }
            itemsByDonation[dId].push({
                item_id: it.item_id,
                medicine_id: it.medicine_id,
                medicine_name: it.medicine_name || it.med_name || "Medicine",
                generic_name: it.generic_name || it.chemical_formula || "",
                category: it.medicine_category || "Other",
                quantity: Number(it.quantity || 0),
                unit: it.unit || "units",
                expiry_date: it.expiry_date ? String(it.expiry_date).slice(0, 10) : "",
                batch_no: it.batch_no || "",
                pack_condition: it.pack_condition || "Sealed",
                is_collected: it.is_collected ? true : false
            });
        }

        const ordRes = await queryDb(
            "SELECT o.order_id, o.order_code, o.ngo_name, o.ngo_email, o.medicines_summary, o.total_quantity, o.package_count, o.urgency, o.reason, o.delivery_address, o.latitude, o.longitude, o.handover_slot, o.status, o.created_at, u.phone AS ngo_phone, u.address AS ngo_address, w.address AS warehouse_address, w.map_address AS warehouse_map_address, w.latitude AS warehouse_lat, w.longitude AS warehouse_lng, wc.name AS wh_city_name FROM dbo.ngo_orders o LEFT JOIN dbo.users u ON o.ngo_user_id = u.user_id LEFT JOIN dbo.warehouses w ON o.warehouse_id = w.warehouse_id LEFT JOIN dbo.cities wc ON w.city_id = wc.city_id WHERE o.rider_id = @riderId ORDER BY o.order_id DESC",
            { riderId: riderId }
        );

        const ordItemsRes = await queryDb(
            "SELECT noi.id, noi.order_id, noi.medicine_id, noi.substitute_medicine_id, noi.quantity_requested, noi.quantity_given, m.name AS medicine_name, m.generic_name, m.chemical_formula, s.name AS substitute_name FROM dbo.ngo_order_items noi INNER JOIN dbo.ngo_orders o ON noi.order_id = o.order_id LEFT JOIN dbo.medicines m ON noi.medicine_id = m.medicine_id LEFT JOIN dbo.medicines s ON noi.substitute_medicine_id = s.medicine_id WHERE o.rider_id = @riderId ORDER BY noi.id ASC",
            { riderId: riderId }
        );

        const itemsByOrder = {};
        const oItemRows = ordItemsRes.recordset || [];
        for (let i = 0; i < oItemRows.length; i++) {
            const it = oItemRows[i];
            const oId = Number(it.order_id);
            if (!itemsByOrder[oId]) {
                itemsByOrder[oId] = [];
            }
            itemsByOrder[oId].push({
                id: it.id,
                medicine_id: it.medicine_id,
                medicine_name: it.medicine_name || "Medicine",
                generic_name: it.generic_name || it.chemical_formula || "",
                substitute_medicine_id: it.substitute_medicine_id || null,
                substitute_name: it.substitute_name || null,
                quantity_requested: Number(it.quantity_requested || 0),
                quantity_given: Number(it.quantity_given || 0)
            });
        }

        const activePickups = [];
        const completedPickups = [];
        const donationDropoffs = [];
        const allTasks = [];
        const donRows = donRes.recordset || [];

        for (let i = 0; i < donRows.length; i++) {
            const d = donRows[i];
            const dId = Number(d.donation_id);
            const rawSt = String(d.status || "Assigned").trim();
            const st = rawSt.toLowerCase();

            if (st === "rejected" || st === "cancelled" || st === "declined") {
                continue;
            }

            const qtyNum = Number(d.quantity || 0);
            const medTitle = d.medicine_name || "Medicine Pickup";
            const itemCity = d.wh_city_name || riderCity;
            const whAddr = d.warehouse_address || d.warehouse_map_address || `${itemCity} Warehouse`;
            const dateStr = d.pickup_date ? String(d.pickup_date).slice(0, 10) : "Today";
            const createdStr = d.created_at ? String(d.created_at).slice(0, 10) : "";

            const isDonDelivered = st === "delivered" || st === "completed" || st === "sorted";
            const isDonCollected = st === "collected" || st === "pickedup" || st === "picked_up" || st === "reached";

            let normalizedStatus = "assigned";
            if (isDonDelivered) {
                normalizedStatus = "delivered";
            } else if (isDonCollected) {
                normalizedStatus = "collected";
            }

            const donationTask = {
                task_type: "donation",
                donation_id: dId,
                code: "#D" + dId,
                city: itemCity,
                city_name: itemCity,
                medicine_name: medTitle,
                title: medTitle,
                quantity: qtyNum,
                unit: "units",
                donor_name: d.donor_name || "Donor",
                donor_phone: d.donor_phone || "N/A",
                person_name: d.donor_name || "Donor",
                phone: d.donor_phone || "N/A",
                address: d.pickup_address || "N/A",
                pickup_address: d.pickup_address || "N/A",
                pickup_date: dateStr,
                pickup_time: dateStr,
                created_at: createdStr,
                pickup_lat: d.pickup_lat,
                pickup_lng: d.pickup_lng,
                warehouse_name: `${itemCity} Warehouse`,
                warehouse_address: whAddr,
                warehouse_lat: d.warehouse_lat,
                warehouse_lng: d.warehouse_lng,
                notes: d.notes || "",
                raw_status: rawSt,
                status: normalizedStatus,
                items: itemsByDonation[dId] || []
            };

            allTasks.push(donationTask);

            if (isDonDelivered) {
                completedPickups.push(donationTask);
                donationDropoffs.push({
                    ...donationTask,
                    status: "delivered"
                });
            } else {
                activePickups.push(donationTask);
                if (isDonCollected) {
                    donationDropoffs.push({
                        ...donationTask,
                        status: "collected"
                    });
                }
            }
        }

        const activeDeliveries = [];
        const completedDeliveries = [];
        const ordRows = ordRes.recordset || [];

        for (let i = 0; i < ordRows.length; i++) {
            const o = ordRows[i];
            const oId = Number(o.order_id);
            const rawSt = String(o.status || "van_prepared").trim();
            const st = rawSt.toLowerCase();

            if (st === "rejected" || st === "cancelled" || st === "declined") {
                continue;
            }

            const qtyNum = Number(o.total_quantity || o.package_count || 0);
            const medTitle = o.medicines_summary || "NGO Delivery";
            const itemCity = o.wh_city_name || riderCity;
            const whAddr = o.warehouse_address || o.warehouse_map_address || `${itemCity} Warehouse`;
            const destAddr = o.delivery_address || o.ngo_address || "NGO Address";
            const slotText = o.handover_slot || "Today";
            const createdStr = o.created_at ? String(o.created_at).slice(0, 10) : "";

            const isOrdDelivered = st === "delivered" || st === "completed";
            const isOrdCollected = st === "collected" || st === "picked_up" || st === "pickedup";

            let normalizedStatus = "assigned";
            if (isOrdDelivered) {
                normalizedStatus = "delivered";
            } else if (isOrdCollected) {
                normalizedStatus = "collected";
            }

            const ngoOrderTask = {
                task_type: "ngo_order",
                order_id: oId,
                code: o.order_code || "#NGO-" + oId,
                city: itemCity,
                city_name: itemCity,
                medicine_name: medTitle,
                title: medTitle,
                quantity: qtyNum,
                unit: "units",
                donor_name: o.ngo_name || "NGO",
                donor_phone: o.ngo_phone || "N/A",
                person_name: o.ngo_name || "NGO",
                phone: o.ngo_phone || "N/A",
                address: destAddr,
                pickup_address: whAddr,
                pickup_date: slotText,
                pickup_time: slotText,
                created_at: createdStr,
                pickup_lat: o.latitude,
                pickup_lng: o.longitude,
                warehouse_name: `${itemCity} Warehouse`,
                warehouse_address: whAddr,
                warehouse_lat: o.warehouse_lat,
                warehouse_lng: o.warehouse_lng,
                notes: o.reason || "",
                raw_status: rawSt,
                status: normalizedStatus,
                items: itemsByOrder[oId] || []
            };

            allTasks.push(ngoOrderTask);

            if (isOrdDelivered) {
                completedDeliveries.push(ngoOrderTask);
                activeDeliveries.push({
                    ...ngoOrderTask,
                    status: "delivered"
                });
            } else if (isOrdCollected) {
                activeDeliveries.push({
                    ...ngoOrderTask,
                    status: "collected"
                });
            } else {
                activePickups.push(ngoOrderTask);
            }
        }

        const allDropoffs = [...activeDeliveries, ...donationDropoffs];
        const totalCompleted = completedPickups.length + completedDeliveries.length;
        const totalAssigned = activePickups.length + activeDeliveries.filter(d => d.status !== "delivered").length;

        return res.status(200).json({
            success: true,
            rider: {
                user_id: riderId,
                full_name: rider.full_name,
                email: rider.email,
                phone: rider.phone,
                city: riderCity,
                vehicle_type: rider.vehicle_type || "Motorbike",
                vehicle_no: rider.vehicle_no || "",
                availability_slot: rider.availability_slot || "Morning",
                is_available: rider.is_available ? true : false
            },
            stats: {
                todays_tasks: allTasks.length,
                assigned: totalAssigned,
                completed: totalCompleted,
                delivered: completedDeliveries.length + completedPickups.length,
                active_pickups: activePickups.length,
                completed_pickups: completedPickups.length,
                active_deliveries: allDropoffs.length,
                completed_deliveries: completedDeliveries.length,
                total_completed: totalCompleted
            },
            all_tasks: allTasks,
            pickups: activePickups,
            deliveries: allDropoffs
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;