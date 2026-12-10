const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/supervisor-home", async (req, res) => {
    try {
        const mgrRoleRes = await queryDb(
            "SELECT TOP 1 role_id FROM dbo.roles WHERE LOWER(role_name) = 'manager'"
        );
        const mgrRoleId = mgrRoleRes.recordset[0] ? Number(mgrRoleRes.recordset[0].role_id) : 0;

        let activeManagers = 0;
        let pendingManagers = 0;

        if (mgrRoleId > 0) {
            const activeMgrRes = await queryDb(
                "SELECT COUNT(*) AS cnt FROM dbo.users WHERE role_id = @roleId AND LOWER(approval_status) = 'approved' AND is_active = 1",
                { roleId: mgrRoleId }
            );
            activeManagers = Number(activeMgrRes.recordset[0]?.cnt || 0);

            const pendingMgrRes = await queryDb(
                "SELECT COUNT(*) AS cnt FROM dbo.users WHERE role_id = @roleId AND LOWER(approval_status) = 'pending'",
                { roleId: mgrRoleId }
            );
            pendingManagers = Number(pendingMgrRes.recordset[0]?.cnt || 0);
        }

        const whRes = await queryDb("SELECT COUNT(*) AS cnt FROM dbo.warehouses");
        const donRes = await queryDb("SELECT COUNT(*) AS cnt FROM dbo.donations");
        const ordRes = await queryDb("SELECT COUNT(*) AS cnt FROM dbo.ngo_orders");
        const trRes = await queryDb("SELECT COUNT(*) AS cnt FROM dbo.stock_transfers");
        const invRes = await queryDb("SELECT ISNULL(SUM(quantity), 0) AS total_stock FROM dbo.inventory");

        return res.status(200).json({
            success: true,
            stats: {
                active_managers: activeManagers,
                pending_manager_requests: pendingManagers,
                total_warehouses: Number(whRes.recordset[0]?.cnt || 0),
                total_donations: Number(donRes.recordset[0]?.cnt || 0),
                total_ngo_orders: Number(ordRes.recordset[0]?.cnt || 0),
                total_transfers: Number(trRes.recordset[0]?.cnt || 0),
                total_stock_units: Number(invRes.recordset[0]?.total_stock || 0)
            }
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;