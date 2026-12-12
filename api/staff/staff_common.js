const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

async function handleStaffProfile(req, res) {
    const rawEmail = req.params.email || req.query.email || "";
    const email = String(rawEmail).trim().toLowerCase();

    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Email is required."
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.city_id, u.created_at, c.name AS city_name, r.role_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id LEFT JOIN dbo.roles r ON u.role_id = r.role_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Staff user not found."
            });
        }

        const u = userRes.recordset[0];
        const cityId = Number(u.city_id || 0);
        const cityName = u.city_name || "N/A";

        const whRes = await queryDb(
            "SELECT TOP 1 warehouse_id, address, map_address, latitude, longitude FROM dbo.warehouses WHERE city_id = @cityId ORDER BY warehouse_id ASC",
            { cityId: cityId }
        );

        const wh = whRes.recordset.length > 0 ? whRes.recordset[0] : null;
        const whId = wh ? Number(wh.warehouse_id) : 0;

        const invRes = await queryDb(
            "SELECT quantity FROM dbo.inventory WHERE warehouse_id = @whId AND LOWER(status) = 'sorted'",
            { whId: whId }
        );

        let totalSorted = 0;
        const rows = invRes.recordset || [];
        for (let i = 0; i < rows.length; i++) {
            totalSorted = totalSorted + Number(rows[i].quantity || 0);
        }

        const roleName = String(u.role_name || "Staff");

        let memberSince = "N/A";
        if (u.created_at) {
            memberSince = new Date(u.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        const warehouseName = whId > 0
            ? (cityName !== "N/A" ? `${cityName} Warehouse` : `Warehouse #${whId}`)
            : "N/A";
        const warehouseAddress = (wh && wh.address) ? String(wh.address).trim() : "N/A";
        const warehouseMapAddress = (wh && wh.map_address) ? String(wh.map_address).trim() : "";
        const warehouseCoordinates = (
            wh &&
            wh.latitude !== null &&
            wh.latitude !== undefined &&
            wh.longitude !== null &&
            wh.longitude !== undefined
        )
            ? `${Number(wh.latitude).toFixed(5)}, ${Number(wh.longitude).toFixed(5)}`
            : "N/A";

        return res.status(200).json({
            success: true,
            full_name: u.full_name,
            name: u.full_name,
            email: u.email,
            phone: u.phone || "N/A",
            city: cityName,
            city_name: cityName,
            role: roleName,
            member_since: memberSince,
            stat_label: roleName.toLowerCase() === "dispatcher" ? "Dispatched Orders" : "Sorted Stock",
            stat_value: totalSorted + " units",
            warehouse_name: warehouseName,
            warehouse_address: warehouseAddress,
            warehouse_map_address: warehouseMapAddress,
            warehouse_coordinates: warehouseCoordinates
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.get("/staff/profile/:email", handleStaffProfile);
router.get("/staff-profile", handleStaffProfile);

module.exports = router;