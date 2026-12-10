const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/supervisor/warehouse-managers", async (req, res) => {
    try {
        const citiesRes = await queryDb(
            "SELECT city_id, name, province_name FROM dbo.cities ORDER BY name ASC"
        );
        const whRes = await queryDb(
            "SELECT warehouse_id, city_id, manager_id, address, map_address, latitude, longitude FROM dbo.warehouses"
        );
        const usersRes = await queryDb(
            "SELECT user_id, full_name, email, phone, city_id, role_id, approval_status, is_active FROM dbo.users"
        );
        const rolesRes = await queryDb(
            "SELECT role_id, role_name FROM dbo.roles"
        );
        const donRes = await queryDb(
            "SELECT donation_id, city_id, warehouse_id, status FROM dbo.donations"
        );
        const invRes = await queryDb(
            "SELECT warehouse_id, quantity FROM dbo.inventory"
        );

        const cities = citiesRes.recordset || [];
        const warehouses = whRes.recordset || [];
        const users = usersRes.recordset || [];
        const roles = rolesRes.recordset || [];
        const donations = donRes.recordset || [];
        const inventory = invRes.recordset || [];

        let managerRoleId = 0;
        let riderRoleId = 0;
        for (let r = 0; r < roles.length; r++) {
            const rn = String(roles[r].role_name || "").trim().toLowerCase();
            if (rn === "manager") {
                managerRoleId = Number(roles[r].role_id);
            } else if (rn === "rider") {
                riderRoleId = Number(roles[r].role_id);
            }
        }

        const list = [];
        let coveredCount = 0;

        for (let i = 0; i < cities.length; i++) {
            const city = cities[i];
            const cityId = Number(city.city_id);

            let wh = null;
            for (let w = 0; w < warehouses.length; w++) {
                if (Number(warehouses[w].city_id) === cityId) {
                    wh = warehouses[w];
                    break;
                }
            }

            let mgr = null;
            if (wh && wh.manager_id) {
                for (let u = 0; u < users.length; u++) {
                    if (
                        Number(users[u].user_id) === Number(wh.manager_id) &&
                        String(users[u].approval_status || "").toLowerCase() === "approved"
                    ) {
                        mgr = users[u];
                        break;
                    }
                }
            }

            if (!mgr && managerRoleId > 0) {
                for (let u = 0; u < users.length; u++) {
                    if (
                        Number(users[u].city_id) === cityId &&
                        Number(users[u].role_id) === managerRoleId &&
                        String(users[u].approval_status || "").toLowerCase() === "approved"
                    ) {
                        mgr = users[u];
                        break;
                    }
                }
            }

            if (mgr) {
                coveredCount = coveredCount + 1;
            }

            const whId = wh ? Number(wh.warehouse_id) : 0;

            let pendingCount = 0;
            for (let d = 0; d < donations.length; d++) {
                const don = donations[d];
                const sameCity =
                    Number(don.city_id) === cityId ||
                    (whId > 0 && Number(don.warehouse_id) === whId);
                const st = String(don.status || "pending").trim().toLowerCase();
                if (sameCity && st === "pending") {
                    pendingCount = pendingCount + 1;
                }
            }

            let totalUnits = 0;
            if (whId > 0) {
                for (let k = 0; k < inventory.length; k++) {
                    if (Number(inventory[k].warehouse_id) === whId) {
                        totalUnits = totalUnits + (Number(inventory[k].quantity) || 0);
                    }
                }
            }

            let ridersCount = 0;
            if (riderRoleId > 0) {
                for (let u = 0; u < users.length; u++) {
                    if (
                        Number(users[u].city_id) === cityId &&
                        Number(users[u].role_id) === riderRoleId &&
                        String(users[u].approval_status || "").toLowerCase() === "approved" &&
                        (users[u].is_active === 1 || users[u].is_active === true)
                    ) {
                        ridersCount = ridersCount + 1;
                    }
                }
            }

            list.push({
                city_id: cityId,
                city: city.name,
                city_name: city.name,
                province: city.province_name || "Pakistan",
                province_name: city.province_name || "Pakistan",
                warehouse_id: whId || null,
                warehouse_address: wh ? wh.address || "" : "",
                user_id: mgr ? mgr.user_id : null,
                manager_id: mgr ? mgr.user_id : null,
                manager_name: mgr ? mgr.full_name : "Not Assigned",
                full_name: mgr ? mgr.full_name : "Not Assigned",
                manager_email: mgr ? mgr.email : "",
                email: mgr ? mgr.email : "",
                manager_phone: mgr ? mgr.phone : "",
                phone: mgr ? mgr.phone : "",
                is_assigned: mgr ? true : false,
                is_active: mgr ? (mgr.is_active ? true : false) : false,
                pending: pendingCount,
                pending_donations: pendingCount,
                units: totalUnits,
                total_units: totalUnits,
                riders: ridersCount,
                riders_count: ridersCount
            });
        }

        return res.status(200).json({
            success: true,
            covered_cities: coveredCount,
            total_cities: cities.length,
            cities: list,
            managers: list
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

async function handleFireOrToggleManager(req, res) {
    const userId = Number(req.body.user_id || req.body.manager_id || 0);
    const cityId = Number(req.body.city_id || 0);
    const action = String(req.body.action || "").trim().toLowerCase();

    try {
        if (action === "fire" || req.path.includes("fire")) {
            if (userId > 0) {
                await queryDb(
                    "UPDATE dbo.users SET approval_status = 'rejected', is_active = 0 WHERE user_id = @uid",
                    { uid: userId }
                );
                await queryDb(
                    "UPDATE dbo.warehouses SET manager_id = NULL WHERE manager_id = @uid",
                    { uid: userId }
                );
            } else if (cityId > 0) {
                await queryDb(
                    "UPDATE dbo.warehouses SET manager_id = NULL WHERE city_id = @cid",
                    { cid: cityId }
                );
            }

            return res.status(200).json({
                success: true,
                message: "Warehouse manager removed!"
            });
        }

        const isActive = req.body.is_active ? 1 : 0;
        if (userId > 0) {
            await queryDb(
                "UPDATE dbo.users SET is_active = @isActive WHERE user_id = @uid",
                { isActive: isActive, uid: userId }
            );
        }

        return res.status(200).json({
            success: true,
            message: isActive ? "Manager activated!" : "Manager deactivated!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.post("/supervisor/manager-toggle", handleFireOrToggleManager);
router.post("/supervisor/fire-manager", handleFireOrToggleManager);

module.exports = router;