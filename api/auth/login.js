const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

async function handleLogin(req, res) {
    const email = String(req.body.email || "").trim().toLowerCase();
    const password = String(req.body.password || "");
    const selectedRole = String(req.body.role || req.body.selected_role || "").trim().toLowerCase();

    try {
        const userResult = await queryDb(
            "SELECT user_id, full_name, email, phone, password_hash, role_id, city_id, approval_status, is_active FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );

        if (userResult.recordset.length === 0) {
            return res.status(401).json({
                success: false,
                message: "Invalid email or password."
            });
        }

        const user = userResult.recordset[0];

        if (String(user.password_hash) !== password) {
            return res.status(401).json({
                success: false,
                message: "Invalid email or password."
            });
        }

        const roleResult = await queryDb(
            "SELECT role_name FROM dbo.roles WHERE role_id = @roleId",
            { roleId: Number(user.role_id) }
        );

        let dbRoleName = "";
        if (roleResult.recordset.length > 0) {
            dbRoleName = String(roleResult.recordset[0].role_name || "").trim().toLowerCase();
        }

        if (selectedRole) {
            const isSupMatch =
                (selectedRole === "supervisor" || selectedRole === "admin") &&
                (dbRoleName === "supervisor" || dbRoleName === "admin");

            if (!isSupMatch && selectedRole !== dbRoleName) {
                return res.status(403).json({
                    success: false,
                    message: `This account is registered as ${dbRoleName}, not ${selectedRole}.`
                });
            }
        }

        const status = String(user.approval_status || "pending").toLowerCase();
        const isActive = user.is_active === 1 || user.is_active === true;

        if (status !== "approved" || !isActive) {
            return res.status(403).json({
                success: false,
                approval_status: status !== "approved" ? status : "inactive"
            });
        }

        return res.status(200).json({
            success: true,
            user: {
                user_id: user.user_id,
                full_name: user.full_name,
                email: user.email,
                phone: user.phone,
                role: dbRoleName,
                city_id: user.city_id
            }
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.post("/login", handleLogin);
router.post("/auth/login", handleLogin);

module.exports = router;