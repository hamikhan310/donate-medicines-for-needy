const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

const GMAIL_REGEX = /^[a-zA-Z0-9._]+@gmail\.com$/;
const PHONE_REGEX = /^03\d{9}$/;
const WAREHOUSE_STAFF_ROLES = new Set(["manager", "sorter", "dispatcher", "rider"]);

const CITY_COORDS = {
    karachi: { lat: 24.8607, lng: 67.0011 },
    hyderabad: { lat: 25.396, lng: 68.3578 },
    sukkur: { lat: 27.7131, lng: 68.8492 },
    quetta: { lat: 30.1798, lng: 66.975 },
    multan: { lat: 30.1575, lng: 71.5249 },
    faisalabad: { lat: 31.4504, lng: 73.135 },
    lahore: { lat: 31.5204, lng: 74.3587 },
    rawalpindi: { lat: 33.5651, lng: 73.0169 },
    islamabad: { lat: 33.6844, lng: 73.0479 },
    peshawar: { lat: 34.0151, lng: 71.5249 }
};

function formatTitleCase(text) {
    return String(text || "")
        .trim()
        .split(/\s+/)
        .filter(Boolean)
        .map((word) => word.charAt(0).toUpperCase() + word.slice(1).toLowerCase())
        .join(" ");
}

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
    const cityName = String(req.body.city_name || req.body.city || "").trim().toLowerCase();
    const rawAddress = String(req.body.address || "").trim();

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
            (!rawAddress ||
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

        let cityId = null;
        let resolvedCityName = formatTitleCase(cityName);

        if (cityName) {
            const cityResult = await queryDb(
                "SELECT TOP 1 city_id, name FROM dbo.cities WHERE LOWER(name) = @cityName",
                { cityName: cityName }
            );
            if (cityResult.recordset.length > 0) {
                cityId = cityResult.recordset[0].city_id;
                resolvedCityName = String(cityResult.recordset[0].name || resolvedCityName).trim();
            }
        }

        const fallbackCoords = CITY_COORDS[resolvedCityName.toLowerCase()] || { lat: null, lng: null };
        let finalLat =
            latitude !== null && !Number.isNaN(latitude) && latitude !== 0
                ? latitude
                : fallbackCoords.lat;
        let finalLng =
            longitude !== null && !Number.isNaN(longitude) && longitude !== 0
                ? longitude
                : fallbackCoords.lng;

        const defaultWhAddress = resolvedCityName
            ? `${resolvedCityName} Central Warehouse`
            : "Central Warehouse";
        let finalAddress = rawAddress || (WAREHOUSE_STAFF_ROLES.has(roleName) ? defaultWhAddress : null);

        if (cityId) {
            const whResult = await queryDb(
                "SELECT TOP 1 warehouse_id, address, latitude, longitude FROM dbo.warehouses WHERE city_id = @cityId",
                { cityId: cityId }
            );

            if (whResult.recordset.length === 0) {
                const whInsertAddress = WAREHOUSE_STAFF_ROLES.has(roleName)
                    ? (rawAddress || defaultWhAddress)
                    : (rawAddress || defaultWhAddress);

                await queryDb(
                    "INSERT INTO dbo.warehouses (city_id, address, latitude, longitude) VALUES (@cityId, @address, @latitude, @longitude)",
                    {
                        cityId: cityId,
                        address: whInsertAddress,
                        latitude: finalLat,
                        longitude: finalLng
                    }
                );
                finalAddress = whInsertAddress;
            } else {
                const whRow = whResult.recordset[0];
                const existingWhAddr = String(whRow.address || "").trim();
                const whLat =
                    whRow.latitude !== null && whRow.latitude !== undefined && Number(whRow.latitude) !== 0
                        ? Number(whRow.latitude)
                        : finalLat;
                const whLng =
                    whRow.longitude !== null && whRow.longitude !== undefined && Number(whRow.longitude) !== 0
                        ? Number(whRow.longitude)
                        : finalLng;

                if (WAREHOUSE_STAFF_ROLES.has(roleName)) {
                    const resolvedWhAddr = existingWhAddr || rawAddress || defaultWhAddress;
                    if (!existingWhAddr || whRow.latitude === null || whRow.longitude === null) {
                        await queryDb(
                            "UPDATE dbo.warehouses SET address = @address, latitude = @latitude, longitude = @longitude WHERE warehouse_id = @whId",
                            {
                                whId: Number(whRow.warehouse_id),
                                address: resolvedWhAddr,
                                latitude: whLat,
                                longitude: whLng
                            }
                        );
                    }
                    finalAddress = resolvedWhAddr;
                    finalLat = whLat;
                    finalLng = whLng;
                }
            }
        }

        const isAutoApproved = roleName === "donor" || roleName === "ngo";
        const approvalStatus = isAutoApproved ? "approved" : "pending";
        const isActive = isAutoApproved ? 1 : 0;

        await queryDb(
            "INSERT INTO dbo.users (full_name, email, phone, password, recovery_phrase, role_id, city_id, address, latitude, longitude, approval_status, is_active, is_available) VALUES (@fullName, @email, @phone, @password, @recoveryPhrase, @roleId, @cityId, @address, @latitude, @longitude, @approvalStatus, @isActive, 1)",
            {
                fullName: fullName,
                email: email,
                phone: phone,
                password: password,
                recoveryPhrase: recoveryPhrase,
                roleId: roleId,
                cityId: cityId,
                address: finalAddress,
                latitude: finalLat,
                longitude: finalLng,
                approvalStatus: approvalStatus,
                isActive: isActive
            }
        );

        return res.status(200).json({
            success: true,
            approval_status: approvalStatus,
            address: finalAddress,
            latitude: finalLat,
            longitude: finalLng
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