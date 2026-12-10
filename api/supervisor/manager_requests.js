const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

async function handleGetManagerRequests(req, res) {
    try {
        const mgrRoleRes = await queryDb(
            "SELECT TOP 1 role_id FROM dbo.roles WHERE LOWER(role_name) = 'manager'"
        );
        const mgrRoleId = mgrRoleRes.recordset[0] ? Number(mgrRoleRes.recordset[0].role_id) : 0;

        if (!mgrRoleId) {
            return res.status(200).json({
                success: true,
                requests: []
            });
        }

        const reqRes = await queryDb(
            "SELECT u.user_id, u.full_name, u.email, u.phone, u.city_id, u.address, u.latitude, u.longitude, u.approval_status, u.created_at, c.name AS city_name, c.province_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE u.role_id = @roleId AND LOWER(u.approval_status) = 'pending' ORDER BY u.user_id DESC",
            { roleId: mgrRoleId }
        );

        const requests = [];
        const rows = reqRes.recordset || [];
        for (let i = 0; i < rows.length; i++) {
            const r = rows[i];
            requests.push({
                user_id: r.user_id,
                full_name: r.full_name,
                email: r.email,
                phone: r.phone,
                city_id: r.city_id,
                city_name: r.city_name || "N/A",
                province_name: r.province_name || "N/A",
                address: r.address || "",
                latitude: r.latitude,
                longitude: r.longitude,
                approval_status: r.approval_status
            });
        }

        return res.status(200).json({
            success: true,
            requests: requests
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

async function handleManagerRequestAction(req, res) {
    const userId = Number(req.body.user_id);
    const action = String(req.body.action || req.body.status || "").trim().toLowerCase();
    const warehouseAddress = String(req.body.warehouse_address || req.body.address || "").trim();
    const mapAddress = String(req.body.map_address || "").trim();
    const latitude =
        req.body.latitude !== undefined && req.body.latitude !== null && req.body.latitude !== ""
            ? Number(req.body.latitude)
            : null;
    const longitude =
        req.body.longitude !== undefined && req.body.longitude !== null && req.body.longitude !== ""
            ? Number(req.body.longitude)
            : null;

    if (!userId) {
        return res.status(400).json({
            success: false,
            message: "user_id is required."
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 user_id, city_id, address, latitude, longitude FROM dbo.users WHERE user_id = @uid",
            { uid: userId }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Manager user not found."
            });
        }

        const mgr = userRes.recordset[0];
        const isApproved =
            action === "approved" ||
            action === "approve" ||
            action === "accept" ||
            action === "accepted";

        if (!isApproved) {
            await queryDb(
                "UPDATE dbo.users SET approval_status = 'rejected', is_active = 0 WHERE user_id = @uid",
                { uid: userId }
            );
            return res.status(200).json({
                success: true,
                message: "Manager request rejected."
            });
        }

        await queryDb(
            "UPDATE dbo.users SET approval_status = 'approved', is_active = 1 WHERE user_id = @uid",
            { uid: userId }
        );

        const cityId = Number(mgr.city_id || 0);
        if (cityId > 0) {
            const finalAddr = warehouseAddress || mgr.address || null;
            const finalLat = latitude !== null && !Number.isNaN(latitude) ? latitude : mgr.latitude;
            const finalLng = longitude !== null && !Number.isNaN(longitude) ? longitude : mgr.longitude;

            const whRes = await queryDb(
                "SELECT TOP 1 warehouse_id FROM dbo.warehouses WHERE city_id = @cityId",
                { cityId: cityId }
            );

            if (whRes.recordset.length > 0) {
                await queryDb(
                    "UPDATE dbo.warehouses SET manager_id = @uid, address = COALESCE(@addr, address), map_address = COALESCE(@mapAddr, map_address), latitude = COALESCE(@lat, latitude), longitude = COALESCE(@lng, longitude) WHERE warehouse_id = @whId",
                    {
                        uid: userId,
                        addr: finalAddr,
                        mapAddr: mapAddress || null,
                        lat: finalLat,
                        lng: finalLng,
                        whId: Number(whRes.recordset[0].warehouse_id)
                    }
                );
            } else {
                await queryDb(
                    "INSERT INTO dbo.warehouses (city_id, manager_id, address, map_address, latitude, longitude) VALUES (@cityId, @uid, @addr, @mapAddr, @lat, @lng)",
                    {
                        cityId: cityId,
                        uid: userId,
                        addr: finalAddr,
                        mapAddr: mapAddress || null,
                        lat: finalLat,
                        lng: finalLng
                    }
                );
            }
        }

        return res.status(200).json({
            success: true,
            message: "Manager approved and assigned to city warehouse!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.get("/supervisor/manager-requests", handleGetManagerRequests);
router.get("/supervisor/manager-request", handleGetManagerRequests);

router.post("/supervisor/manager-action", handleManagerRequestAction);
router.post("/supervisor/manager-request-action", handleManagerRequestAction);

module.exports = router;