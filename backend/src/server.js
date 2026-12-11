const http = require("node:http");
const mysql = require("mysql2/promise");

const port = Number(process.env.PORT || 3000);
const database = mysql.createPool({
  host: process.env.DB_HOST || "db",
  user: process.env.DB_USER || "root",
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME || "int504_lab",
  waitForConnections: true,
  connectionLimit: 5,
  // This is limited to the private Docker network in this disposable mock lab.
  allowPublicKeyRetrieval: true,
});

function sendJson(response, statusCode, payload) {
  response.writeHead(statusCode, {
    "content-type": "application/json; charset=utf-8",
  });
  response.end(JSON.stringify(payload));
}

const server = http.createServer(async (request, response) => {
  const pathname = new URL(request.url || "/", "http://localhost").pathname;

  if (request.method === "GET" && pathname === "/api/status") {
    sendJson(response, 200, { status: "ready" });
    return;
  }

  if (request.method === "GET" && pathname === "/api/schedule") {
    try {
      const [courses] = await database.query(`
        SELECT section, course_code, course_name, class_day,
               start_time, end_time, classroom, instructor
        FROM class_schedule
        ORDER BY FIELD(class_day, 'จันทร์', 'อังคาร', 'พุธ', 'พฤหัสบดี', 'ศุกร์'),
                 start_time, section
      `);
      sendJson(response, 200, { courses });
    } catch (error) {
      console.error("Failed to load class schedule:", error);
      sendJson(response, 500, { error: "Failed to load class schedule" });
    }
    return;
  }

  sendJson(response, 404, { error: "Not found" });
});

server.listen(port, "0.0.0.0", () => {
  console.log(`Mock backend listening on port ${port}`);
});
