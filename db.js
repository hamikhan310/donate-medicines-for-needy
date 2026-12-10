const sql = require("mssql");

const config = {
    user: "hammad",
    password: "Hammad12345",
    server: "localhost",
    database: "DonateMedicines",
    options: {
        encrypt: false,
        trustServerCertificate: true
    }
};

const poolPromise = sql.connect(config);

poolPromise.then(() => {
    console.log("Connected to MS SQL Server successfully.");
}).catch((err) => {
    console.log("Database Connection Failed:", err);
});

async function queryDb(queryText, params = {}) {
    const pool = await poolPromise;
    const req = pool.request();

    const keys = Object.keys(params);
    for (let i = 0; i < keys.length; i++) {
        const key = keys[i];
        req.input(key, params[key]);
    }

    return await req.query(queryText);
}

module.exports = {
    sql,
    poolPromise,
    queryDb
};