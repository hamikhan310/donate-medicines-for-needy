const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

const GMAIL_REGEX = /^[a-zA-Z0-9._]+@gmail\.com$/;
const PHONE_REGEX = /^03\d{9}$/;

router.get("/locations", async (req, res) => {
    try {
        const cityResult = await queryDb(
            "SELECT city_id, name, province_name FROM dbo.cities ORDER BY name ASC"
        );

        const citiesByProvince = {};
        const rows = cityResult.recordset || [];

        for (let i = 0; i < rows.length; i++) {
            const provName = String(rows[i].province_name || "").trim();
            const cityName = String(rows[i].name || "").trim();

            if (!provName || !cityName) {
                continue;
            }

            if (!citiesByProvince[provName]) {
                citiesByProvince[provName] = [];
            }

            if (!citiesByProvince[provName].includes(cityName)) {
                citiesByProvince[provName].push(cityName);
            }
        }

        const provinces = Object.keys(citiesByProvince).sort();

        return res.status(200).json({
            success: true,
            provinces: provinces,
            cities_by_province: citiesByProvince
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

async function handleSignup(req, res) {
    const fullName = String(req.body.full_name || "").trim();
    const email = String(req.body.email || "").trim().toLowerCase();
    const phone = String(req.body.phone_number || req.body.phone || "").trim();
    const password = String(req.body.password || "");
    const recoveryPhrase = String(req.body.recovery_phrase || "").trim();
    const roleName = String(req.body.role_name || req.body.role || "").trim().toLowerCase();
    const cityName = String(req.body.city_name || "").trim().toLowerCase();
    const address = String(req.body.address || "").trim();
    const registrationNo = String(
        req.body.registration_no || req.body.ngo_registration_no || ""
    ).trim();
    const vehicleType = String(req.body.vehicle_type || "").trim() || null;
    const vehicleNo = String(req.body.vehicle_no || "").trim() || null;
    const availabilitySlot = String(req.body.availability_slot || "").trim() || null;

    let latitude = null;
    if (req.body.latitude !== undefined && req.body.latitude !== null && req.body.latitude !== "") {
        latitude = Number(req.body.latitude);
    }

    let longitude = null;
    if (req.body.longitude !== undefined && req.body.longitude !== null && req.body.longitude !== "") {
        longitude = Number(req.body.longitude);
    }

    try {
        if (!GMAIL_REGEX.test(email)) {
            return res.status(400).json({
                success: false,
                message: "Email must use letters, numbers, _ or . before @gmail.com."
            });
        }

        if (!PHONE_REGEX.test(phone)) {
            return res.status(400).json({
                success: false,
                message: "Phone number must be 11 digits and start with 03."
            });
        }

        const requiresLocation = roleName === "donor" || roleName === "ngo";
        if (
            requiresLocation &&
            (!address ||
                latitude === null ||
                longitude === null ||
                Number.isNaN(latitude) ||
                Number.isNaN(longitude))
        ) {
            return res.status(400).json({
                success: false,
                message: `${roleName === "ngo" ? "NGO" : "Donor"} must pick location from map or use current address.`
            });
        }

        const emailCheck = await queryDb(
            "SELECT user_id FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );
        if (emailCheck.recordset.length > 0) {
            return res.status(400).json({
                success: false,
                message: "Email already exists."
            });
        }

        const phoneCheck = await queryDb(
            "SELECT user_id FROM dbo.users WHERE phone = @phone",
            { phone: phone }
        );
        if (phoneCheck.recordset.length > 0) {
            return res.status(400).json({
                success: false,
                message: "Phone already exists."
            });
        }

        const roleResult = await queryDb(
            "SELECT TOP 1 role_id FROM dbo.roles WHERE LOWER(role_name) = @roleName",
            { roleName: roleName }
        );
        const roleId = roleResult.recordset.length > 0 ? roleResult.recordset[0].role_id : null;
        if (!roleId) {
            return res.status(400).json({
                success: false,
                message: "Role not found."
            });
        }

        const cityResult = await queryDb(
            "SELECT TOP 1 city_id FROM dbo.cities WHERE LOWER(name) = @cityName",
            { cityName: cityName }
        );
        const cityId = cityResult.recordset.length > 0 ? cityResult.recordset[0].city_id : null;

        if (cityId) {
            const whResult = await queryDb(
                "SELECT TOP 1 warehouse_id FROM dbo.warehouses WHERE city_id = @cityId",
                { cityId: cityId }
            );
            if (whResult.recordset.length === 0) {
                await queryDb(
                    "INSERT INTO dbo.warehouses (city_id) VALUES (@cityId)",
                    { cityId: cityId }
                );
            }
        }

        const isAutoApproved = roleName === "donor" || roleName === "ngo";
        const approvalStatus = isAutoApproved ? "approved" : "pending";
        const isActive = isAutoApproved ? 1 : 0;

        let ngoRegFinal = null;
        if (roleName === "ngo") {
            ngoRegFinal = registrationNo || `NGO-${Date.now()}`;
        }

        await queryDb(
            "INSERT INTO dbo.users (full_name, email, phone, password_hash, recovery_phrase, role_id, city_id, address, latitude, longitude, approval_status, is_active, ngo_registration_no, vehicle_type, vehicle_no, availability_slot, is_available) VALUES (@fullName, @email, @phone, @password, @recoveryPhrase, @roleId, @cityId, @address, @latitude, @longitude, @approvalStatus, @isActive, @ngoRegNo, @vehicleType, @vehicleNo, @availabilitySlot, 1)",
            {
                fullName: fullName,
                email: email,
                phone: phone,
                password: password,
                recoveryPhrase: recoveryPhrase,
                roleId: roleId,
                cityId: cityId,
                address: address || null,
                latitude: latitude,
                longitude: longitude,
                approvalStatus: approvalStatus,
                isActive: isActive,
                ngoRegNo: ngoRegFinal,
                vehicleType: vehicleType,
                vehicleNo: vehicleNo,
                availabilitySlot: availabilitySlot
            }
        );

        return res.status(200).json({
            success: true,
            approval_status: approvalStatus,
            address: address || null,
            latitude: latitude,
            longitude: longitude
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.post("/signup", handleSignup);
router.post("/auth/signup", handleSignup);

module.exports = router;