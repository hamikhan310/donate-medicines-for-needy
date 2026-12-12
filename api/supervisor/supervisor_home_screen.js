const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/supervisor-home", async (req, res) => {
    try {
        const mgrRoleRes = await queryDb(
            "SELECT role_id FROM dbo.roles WHERE LOWER(LTRIM(RTRIM(role_name))) IN ('manager', 'warehouse manager')"
        );
        const mgrRoleIds = [];
        for (let i = 0; i < (mgrRoleRes.recordset || []).length; i++) {
            mgrRoleIds.push(Number(mgrRoleRes.recordset[i].role_id));
        }

        const citiesRes = await queryDb(
            "SELECT city_id, name FROM dbo.cities ORDER BY name ASC"
        );
        const usersRes = await queryDb(
            "SELECT user_id, full_name, role_id, city_id, approval_status, is_active FROM dbo.users"
        );
        const trRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.stock_transfers"
        );

        const cities = citiesRes.recordset || [];
        const users = usersRes.recordset || [];
        const cityTransfersCount = Number(trRes.recordset[0]?.cnt || 0);

        let activeManagersCount = 0;
        let managerRequestsCount = 0;

        for (let i = 0; i < users.length; i++) {
            const u = users[i];
            if (!mgrRoleIds.includes(Number(u.role_id))) {
                continue;
            }
            const st = String(u.approval_status || "").trim().toLowerCase();
            const isAct = u.is_active === 1 || u.is_active === true;

            if (st === "approved" && isAct) {
                activeManagersCount = activeManagersCount + 1;
            } else if (st === "pending") {
                managerRequestsCount = managerRequestsCount + 1;
            }
        }

        const cityList = [];
        for (let i = 0; i < cities.length; i++) {
            const c = cities[i];
            const cid = Number(c.city_id);
            let assignedManager = "Not Assigned";
            let pendingInCity = 0;

            for (let u = 0; u < users.length; u++) {
                const usr = users[u];
                if (
                    Number(usr.city_id || 0) === cid &&
                    mgrRoleIds.includes(Number(usr.role_id))
                ) {
                    const st = String(usr.approval_status || "").trim().toLowerCase();
                    const isAct = usr.is_active === 1 || usr.is_active === true;

                    if (st === "approved" && isAct) {
                        assignedManager = usr.full_name || "Assigned";
                    } else if (st === "pending") {
                        pendingInCity = pendingInCity + 1;
                    }
                }
            }

            cityList.push({
                city_id: cid,
                city_name: c.name,
                manager_name: assignedManager,
                pending_count: pendingInCity
            });
        }

        return res.status(200).json({
            success: true,
            counts: {
                cities: cities.length,
                active_managers: activeManagersCount,
                manager_requests: managerRequestsCount,
                city_transfers: cityTransfersCount
            },
            cities: cityList
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;