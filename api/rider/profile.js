const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/rider-profile", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Rider email is required."
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.city_id, u.vehicle_type, u.vehicle_no, u.availability_slot, u.is_available, u.created_at, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Rider account not found."
            });
        }

        const rider = userRes.recordset[0];
        const riderId = Number(rider.user_id);

        const donCountRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.donations WHERE rider_id = @riderId AND LOWER(status) IN ('delivered', 'completed', 'sorted')",
            { riderId: riderId }
        );
        const ordCountRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.ngo_orders WHERE rider_id = @riderId AND LOWER(status) IN ('delivered', 'completed')",
            { riderId: riderId }
        );

        const completedPickups = Number(donCountRes.recordset[0]?.cnt || 0);
        const completedDeliveries = Number(ordCountRes.recordset[0]?.cnt || 0);
        const totalTrips = completedPickups + completedDeliveries;

        let memberSince = "N/A";
        if (rider.created_at) {
            memberSince = new Date(rider.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        return res.status(200).json({
            success: true,
            user_id: riderId,
            full_name: rider.full_name || "Rider",
            email: rider.email || "",
            phone: rider.phone || "N/A",
            city: rider.city_name || "N/A",
            member_since: memberSince,
            role: "Delivery Rider",
            vehicle_type: rider.vehicle_type || "Motorbike",
            vehicle_no: rider.vehicle_no || "N/A",
            availability_slot: rider.availability_slot || "Morning",
            is_available: rider.is_available ? true : false,
            completed_pickups: completedPickups,
            completed_deliveries: completedDeliveries,
            stat_label: "Completed Trips",
            stat_value: `${totalTrips} trips`
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/rider/update-profile", async (req, res) => {
    const email = String(req.body.email || "").trim().toLowerCase();
    const vehicleType = String(req.body.vehicle_type || "").trim() || null;
    const vehicleNo = String(req.body.vehicle_no || "").trim() || null;
    const availabilitySlot = String(req.body.availability_slot || "").trim() || null;
    const isAvailable = req.body.is_available !== undefined ? (req.body.is_available ? 1 : 0) : null;

    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Rider email is required."
        });
    }

    try {
        await queryDb(
            "UPDATE dbo.users SET vehicle_type = COALESCE(@vType, vehicle_type), vehicle_no = COALESCE(@vNo, vehicle_no), availability_slot = COALESCE(@slot, availability_slot), is_available = COALESCE(@avail, is_available) WHERE LOWER(email) = @email",
            {
                vType: vehicleType,
                vNo: vehicleNo,
                slot: availabilitySlot,
                avail: isAvailable,
                email: email
            }
        );

        return res.status(200).json({
            success: true,
            message: "Rider profile updated successfully!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;