const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/cities", async (req, res) => {
    try {
        const result = await queryDb(
            "SELECT city_id, name, province_id, province_name FROM dbo.cities ORDER BY name ASC"
        );

        return res.status(200).json({
            success: true,
            cities: result.recordset || []
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;