const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/rider/portal", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        let rider = null;
        if (email) {
            const uRes = await queryDb(
                "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.city_id, u.vehicle_type, u.vehicle_no, u.availability_slot, u.is_available, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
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
                "SELECT d.donation_id, d.warehouse_id, d.medicine_name, d.quantity, d.pickup_address, d.pickup_lat, d.pickup_lng, d.notes, d.status, u.full_name AS donor_name, u.phone AS donor_phone FROM dbo.donations d LEFT JOIN dbo.users u ON d.donor_id = u.user_id WHERE d.rider_id = @riderId ORDER BY d.donation_id DESC",
                { riderId: riderId }
            );
            ordRes = await queryDb(
                "SELECT o.order_id, o.order_code, o.warehouse_id, o.ngo_name, o.medicines_summary, o.total_quantity, o.delivery_address, o.latitude, o.longitude, o.handover_slot, o.status, u.phone AS ngo_phone FROM dbo.ngo_orders o LEFT JOIN dbo.users u ON o.ngo_user_id = u.user_id WHERE o.rider_id = @riderId ORDER BY o.order_id DESC",
                { riderId: riderId }
            );
        } else {
            donRes = await queryDb(
                "SELECT d.donation_id, d.warehouse_id, d.medicine_name, d.quantity, d.pickup_address, d.pickup_lat, d.pickup_lng, d.notes, d.status, u.full_name AS donor_name, u.phone AS donor_phone FROM dbo.donations d LEFT JOIN dbo.users u ON d.donor_id = u.user_id ORDER BY d.donation_id DESC"
            );
            ordRes = await queryDb(
                "SELECT o.order_id, o.order_code, o.warehouse_id, o.ngo_name, o.medicines_summary, o.total_quantity, o.delivery_address, o.latitude, o.longitude, o.handover_slot, o.status, u.phone AS ngo_phone FROM dbo.ngo_orders o LEFT JOIN dbo.users u ON o.ngo_user_id = u.user_id ORDER BY o.order_id DESC"
            );
        }

        const whRes = await queryDb(
            "SELECT w.warehouse_id, w.city_id, w.latitude, w.longitude, c.name AS city_name FROM dbo.warehouses w LEFT JOIN dbo.cities c ON w.city_id = c.city_id"
        );
        const warehouses = whRes.recordset || [];

        const pickupsList = [];
        const deliveriesList = [];

        const dons = donRes.recordset || [];
        for (let i = 0; i < dons.length; i++) {
            const d = dons[i];
            const st = String(d.status || "").trim().toLowerCase();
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

            const row = {
                task_type: "donation",
                record_id: d.donation_id,
                donation_id: d.donation_id,
                code: "#D" + d.donation_id,
                medicine_name: d.medicine_name || "Medicine",
                quantity: Number(d.quantity || 0),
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
                deliveriesList.push(row);
            } else {
                pickupsList.push(row);
            }
        }

        const ords = ordRes.recordset || [];
        for (let i = 0; i < ords.length; i++) {
            const o = ords[i];
            const st = String(o.status || "").trim().toLowerCase();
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

            const row = {
                task_type: "ngo_order",
                record_id: o.order_id,
                order_id: o.order_id,
                code: o.order_code || "#NGO-" + o.order_id,
                medicine_name: o.medicines_summary || "Medicine Request",
                quantity: Number(o.total_quantity || 0),
                address: o.delivery_address || "",
                warehouse_name: whName,
                warehouse_address: whName,
                warehouse_lat: whLat,
                warehouse_lng: whLng,
                pickup_lat: o.latitude,
                pickup_lng: o.longitude,
                pickup_time: o.handover_slot || "Today",
                notes: "",
                donor_name: o.ngo_name || "NGO",
                donor_phone: o.ngo_phone || "",
                status: isCompleted ? "delivered" : (isPickedFromWarehouse ? "picked_up" : "assigned"),
                raw_status: o.status || "en_route"
            };

            if (isCompleted) {
                deliveriesList.push(row);
            } else {
                pickupsList.push(row);
            }
        }

        return res.status(200).json({
            success: true,
            rider: rider,
            pickups: pickupsList,
            deliveries: deliveriesList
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
    const slot = String(req.body.availability_slot || "").trim();

    try {
        if (slot) {
            await queryDb(
                "UPDATE dbo.users SET is_available = @avail, availability_slot = @slot WHERE LOWER(email) = @email",
                {
                    avail: isAvailable,
                    slot: slot,
                    email: email
                }
            );
        } else {
            await queryDb(
                "UPDATE dbo.users SET is_available = @avail WHERE LOWER(email) = @email",
                {
                    avail: isAvailable,
                    email: email
                }
            );
        }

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