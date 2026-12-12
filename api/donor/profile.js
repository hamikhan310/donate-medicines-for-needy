const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/donor-profile", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        const userResult = await queryDb(
            "SELECT u.user_id, u.full_name, u.email, u.phone, u.address, u.latitude, u.longitude, u.created_at, c.name AS city_name, r.role_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id LEFT JOIN dbo.roles r ON u.role_id = r.role_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userResult.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Donor account not found."
            });
        }

        const user = userResult.recordset[0];
        const uid = Number(user.user_id);

        const statsResult = await queryDb(
            "SELECT ISNULL(SUM(quantity), 0) AS total_medicines FROM dbo.donations WHERE donor_id = @uid AND LOWER(ISNULL(status, '')) NOT IN ('rejected', 'cancelled', 'declined')",
            { uid: uid }
        );

        const latestLocResult = await queryDb(
            "SELECT TOP 1 pickup_address, pickup_lat, pickup_lng FROM dbo.donations WHERE donor_id = @uid AND pickup_address IS NOT NULL AND LTRIM(RTRIM(pickup_address)) <> '' ORDER BY donation_id DESC",
            { uid: uid }
        );

        const totalMedicines = Number(statsResult.recordset[0]?.total_medicines || 0);
        const latestLoc = latestLocResult.recordset[0] || {};

        let memberSince = "N/A";
        if (user.created_at) {
            memberSince = new Date(user.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        const rawRole = String(user.role_name || "Donor").trim();
        const formattedRole = rawRole.charAt(0).toUpperCase() + rawRole.slice(1);

        const userAddr = String(user.address || "").trim();
        const recentPickupAddr = String(latestLoc.pickup_address || "").trim();
        const donorAddress = userAddr || recentPickupAddr || "N/A";
        const donorMapAddress = userAddr && recentPickupAddr && userAddr !== recentPickupAddr
            ? recentPickupAddr
            : "";

        const lat = user.latitude ?? latestLoc.pickup_lat;
        const lng = user.longitude ?? latestLoc.pickup_lng;
        const donorCoordinates = (lat !== null && lat !== undefined && lng !== null && lng !== undefined)
            ? `${Number(lat).toFixed(5)}, ${Number(lng).toFixed(5)}`
            : "N/A";

        return res.status(200).json({
            success: true,
            full_name: user.full_name || "Donor",
            email: user.email || "",
            phone: user.phone || "N/A",
            role: formattedRole,
            city: user.city_name || "N/A",
            member_since: memberSince,
            total_donated: totalMedicines,
            stat_label: "Total Donated",
            stat_value: `${totalMedicines} medicines`,
            donor_address: donorAddress,
            donor_map_address: donorMapAddress,
            donor_coordinates: donorCoordinates
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            error: err.message
        });
    }
});

module.exports = router;