const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

const GMAIL_REGEX = /^[a-zA-Z0-9._]+@gmail\.com$/;
const PHONE_REGEX = /^03\d{9}$/;

router.get("/profile/details", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Email is required."
        });
    }

    try {
        const userRes = await queryDb(
            `SELECT TOP 1
                u.user_id,
                u.full_name,
                u.email,
                u.phone,
                u.city_id,
                u.address,
                u.latitude,
                u.longitude,
                u.ngo_registration_no,
                u.vehicle_type,
                u.vehicle_no,
                u.availability_slot,
                u.is_available,
                c.name AS city_name,
                c.province_name,
                r.role_name
             FROM dbo.users u
             LEFT JOIN dbo.cities c ON u.city_id = c.city_id
             LEFT JOIN dbo.roles r ON u.role_id = r.role_id
             WHERE LOWER(u.email) = @email`,
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "User account not found."
            });
        }

        const u = userRes.recordset[0];
        return res.status(200).json({
            success: true,
            user: {
                user_id: u.user_id,
                full_name: u.full_name || "",
                email: u.email || "",
                phone: u.phone || "",
                role_name: String(u.role_name || "").toLowerCase(),
                province_name: u.province_name || "",
                city_name: u.city_name || "",
                address: u.address || "",
                latitude: u.latitude !== null && u.latitude !== undefined ? Number(u.latitude) : null,
                longitude: u.longitude !== null && u.longitude !== undefined ? Number(u.longitude) : null,
                ngo_registration_no: u.ngo_registration_no || "",
                vehicle_type: u.vehicle_type || "Motorbike",
                vehicle_no: u.vehicle_no || "",
                availability_slot: u.availability_slot || "Morning",
                is_available: u.is_available ? true : false
            }
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/profile/update", async (req, res) => {
    const currentEmail = String(req.body.current_email || "").trim().toLowerCase();
    const password = String(req.body.password || "");
    const fullName = String(req.body.full_name || "").trim();
    const newEmail = String(req.body.email || "").trim().toLowerCase();
    const phone = String(req.body.phone_number || req.body.phone || "").trim();
    const provinceName = String(req.body.province_name || "").trim().toLowerCase();
    const cityName = String(req.body.city_name || "").trim().toLowerCase();
    const address = String(req.body.address || "").trim();
    const registrationNo = String(
        req.body.registration_no || req.body.ngo_registration_no || ""
    ).trim();
    const vehicleType = String(req.body.vehicle_type || "").trim() || null;
    const vehicleNo = String(req.body.vehicle_no || "").trim() || null;
    const availabilitySlot = String(req.body.availability_slot || "").trim() || null;
    const isAvailable =
        req.body.is_available !== undefined ? (req.body.is_available ? 1 : 0) : null;

    let latitude = null;
    if (req.body.latitude !== undefined && req.body.latitude !== null && req.body.latitude !== "") {
        latitude = Number(req.body.latitude);
    }

    let longitude = null;
    if (req.body.longitude !== undefined && req.body.longitude !== null && req.body.longitude !== "") {
        longitude = Number(req.body.longitude);
    }

    try {
        const lookupEmail = currentEmail || newEmail;

        if (!lookupEmail) {
            return res.status(400).json({
                success: false,
                message: "Email is required."
            });
        }

        if (!password) {
            return res.status(400).json({
                success: false,
                message: "Please confirm your current password to update profile."
            });
        }

        const userRes = await queryDb(
            `SELECT TOP 1
                u.user_id,
                u.password_hash,
                u.full_name,
                u.phone,
                u.city_id,
                u.address,
                u.latitude,
                u.longitude,
                c.name AS existing_city_name,
                c.province_name AS existing_province_name,
                r.role_name
             FROM dbo.users u
             LEFT JOIN dbo.cities c ON u.city_id = c.city_id
             LEFT JOIN dbo.roles r ON u.role_id = r.role_id
             WHERE LOWER(u.email) = @lookupEmail`,
            { lookupEmail: lookupEmail }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "User account not found."
            });
        }

        const existingUser = userRes.recordset[0];
        if (String(existingUser.password_hash || "") !== password) {
            return res.status(401).json({
                success: false,
                message: "Incorrect password. Profile was not updated."
            });
        }

        const userId = Number(existingUser.user_id);
        const roleName = String(existingUser.role_name || "").trim().toLowerCase();
        const isManager = roleName === "manager" || roleName === "warehouse manager";
        const targetEmail = newEmail || lookupEmail;

        if (!GMAIL_REGEX.test(targetEmail)) {
            return res.status(400).json({
                success: false,
                message: "Email must use letters, numbers, _ or . before @gmail.com."
            });
        }

        const finalFullName = fullName || String(existingUser.full_name || "").trim();
        if (!finalFullName) {
            return res.status(400).json({
                success: false,
                message: "Full name is missing on account."
            });
        }

        const finalPhone = phone || String(existingUser.phone || "").trim();
        if (finalPhone && !PHONE_REGEX.test(finalPhone)) {
            return res.status(400).json({
                success: false,
                message: "Phone number must be 11 digits and start with 03."
            });
        }

        const emailDup = await queryDb(
            "SELECT user_id FROM dbo.users WHERE LOWER(email) = @email AND user_id <> @userId",
            { email: targetEmail, userId: userId }
        );
        if (emailDup.recordset.length > 0) {
            return res.status(400).json({
                success: false,
                message: "Email already exists."
            });
        }

        if (finalPhone) {
            const phoneDup = await queryDb(
                "SELECT user_id FROM dbo.users WHERE phone = @phone AND user_id <> @userId",
                { phone: finalPhone, userId: userId }
            );
            if (phoneDup.recordset.length > 0) {
                return res.status(400).json({
                    success: false,
                    message: "Phone already exists."
                });
            }
        }

        // Managers cannot change their assigned province or city; other roles keep existing when blank
        let cityId = existingUser.city_id;
        let finalProvince = String(existingUser.existing_province_name || "").trim();
        let finalCity = String(existingUser.existing_city_name || "").trim();

        if (!isManager && (cityName || provinceName)) {
            const targetCityQuery = cityName || finalCity.toLowerCase();
            const targetProvQuery = provinceName || finalProvince.toLowerCase();

            let cityResult;
            if (targetCityQuery && targetProvQuery) {
                cityResult = await queryDb(
                    "SELECT TOP 1 city_id, name, province_name FROM dbo.cities WHERE LOWER(name) = @cityName AND LOWER(province_name) = @provName",
                    { cityName: targetCityQuery, provName: targetProvQuery }
                );
            }
            if (!cityResult || cityResult.recordset.length === 0) {
                if (targetCityQuery) {
                    cityResult = await queryDb(
                        "SELECT TOP 1 city_id, name, province_name FROM dbo.cities WHERE LOWER(name) = @cityName",
                        { cityName: targetCityQuery }
                    );
                } else {
                    cityResult = await queryDb(
                        "SELECT TOP 1 city_id, name, province_name FROM dbo.cities WHERE LOWER(province_name) = @provName",
                        { provName: targetProvQuery }
                    );
                }
            }

            if (!cityResult || cityResult.recordset.length === 0) {
                return res.status(400).json({
                    success: false,
                    message: "Selected province or city not found."
                });
            }

            cityId = cityResult.recordset[0].city_id;
            finalCity = String(cityResult.recordset[0].name || "").trim();
            finalProvince = String(cityResult.recordset[0].province_name || "").trim();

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

        const finalAddress = address || existingUser.address || null;
        const finalLat =
            latitude !== null && !Number.isNaN(latitude)
                ? latitude
                : existingUser.latitude;
        const finalLng =
            longitude !== null && !Number.isNaN(longitude)
                ? longitude
                : existingUser.longitude;

        await queryDb(
            `UPDATE dbo.users
             SET full_name = @fullName,
                 email = @email,
                 phone = @phone,
                 city_id = @cityId,
                 address = @address,
                 latitude = @latitude,
                 longitude = @longitude,
                 ngo_registration_no = CASE WHEN @roleName = 'ngo' THEN COALESCE(@ngoRegNo, ngo_registration_no) ELSE ngo_registration_no END,
                 vehicle_type = CASE WHEN @roleName = 'rider' THEN COALESCE(@vehicleType, vehicle_type) ELSE vehicle_type END,
                 vehicle_no = CASE WHEN @roleName = 'rider' THEN COALESCE(@vehicleNo, vehicle_no) ELSE vehicle_no END,
                 availability_slot = CASE WHEN @roleName = 'rider' THEN COALESCE(@availabilitySlot, availability_slot) ELSE availability_slot END,
                 is_available = CASE WHEN @roleName = 'rider' THEN COALESCE(@isAvailable, is_available) ELSE is_available END
             WHERE user_id = @userId`,
            {
                userId: userId,
                fullName: finalFullName,
                email: targetEmail,
                phone: finalPhone || null,
                cityId: cityId,
                address: finalAddress,
                latitude: finalLat,
                longitude: finalLng,
                roleName: roleName,
                ngoRegNo: registrationNo || null,
                vehicleType: vehicleType,
                vehicleNo: vehicleNo,
                availabilitySlot: availabilitySlot,
                isAvailable: isAvailable
            }
        );

        return res.status(200).json({
            success: true,
            message: "Profile updated successfully!",
            email: targetEmail,
            full_name: finalFullName,
            phone: finalPhone,
            province_name: finalProvince,
            city_name: finalCity,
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
});

module.exports = router;