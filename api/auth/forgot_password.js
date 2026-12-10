const express = require("express");
const router = express.Router();
const bcrypt = require("bcryptjs");
const { queryDb } = require("../../db");

async function handleForgotPassword(req, res) {
    const email = String(req.body.email || "").trim().toLowerCase();
    const recoveryPhrase = String(req.body.recovery_phrase || "").trim();
    const newPassword = String(req.body.new_password || "").trim();

    if (!email || !recoveryPhrase || !newPassword) {
        return res.status(400).json({
            success: false,
            message: "Email, recovery phrase, and new password are required."
        });
    }

    try {
        const userResult = await queryDb(
            "SELECT user_id, recovery_phrase FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );

        if (userResult.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "No account found with this email."
            });
        }

        const user = userResult.recordset[0];
        const storedPhrase = String(user.recovery_phrase || "").trim();

        if (!storedPhrase) {
            return res.status(400).json({
                success: false,
                message: "Recovery phrase not set for this account."
            });
        }

        let isMatch = false;

        if (
            storedPhrase.startsWith("$2a$") ||
            storedPhrase.startsWith("$2b$") ||
            storedPhrase.startsWith("$2y$")
        ) {
            isMatch = await bcrypt.compare(recoveryPhrase, storedPhrase);
            if (!isMatch) {
                isMatch = await bcrypt.compare(recoveryPhrase.toLowerCase(), storedPhrase);
            }
        } else {
            isMatch = recoveryPhrase.toLowerCase() === storedPhrase.toLowerCase();
        }

        if (!isMatch) {
            return res.status(401).json({
                success: false,
                message: "Incorrect recovery phrase!"
            });
        }

        await queryDb(
            "UPDATE dbo.users SET password_hash = @newPassword WHERE user_id = @userId",
            {
                newPassword: newPassword,
                userId: Number(user.user_id)
            }
        );

        return res.status(200).json({
            success: true,
            message: "Password updated successfully! Please login."
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.post("/forgot-password", handleForgotPassword);
router.post("/auth/forgot-password", handleForgotPassword);

module.exports = router;