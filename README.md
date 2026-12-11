# INT504 project deployment guide

This guide is written for the current Group 33 project. It does not include the actual project source, real database seed files, credentials, or certificates. The root `compose.yaml` and the small app files in this folder are only a local mock lab, not the course project. The deployment guidance below applies to the full course repository. Use it only with a VM and repository you are authorized to deploy.

## בקצרה: קובצי הדוגמה

- `.env.example` הוא תבנית לערכי Compose של mock lab ให้คัดลอกเป็น `.env` ข้าง `compose.yaml` แล้วปรับค่าตามต้องการ Compose จะนำค่าไปแทน `${...}` ในไฟล์และส่งค่าเข้า container เฉพาะตัวแปรที่ระบุใน `environment:`
- `backend/.env.example` เป็นตัวอย่างสำหรับ backend จริงเมื่อต้องรันนอก Compose โดยใช้ `127.0.0.1`; ใน Docker network ให้ใช้ชื่อ service เช่น `db` แทน
- ไฟล์ `.env` และ `backend/.env` ถูกเพิ่มใน `.gitignore` อย่า commit ค่าจริง
- `compose.override.yaml.example` ช่วยให้ Nginx ใช้ใบรับรองที่สร้างไว้บนเครื่อง host ให้คัดลอกเป็น `compose.override.yaml` ในโฟลเดอร์หลักของโปรเจกต์
- `proxy/create-self-signed-cert.sh.example` สร้างใบรับรองชั่วคราวสำหรับทดสอบเท่านั้น ให้รันจากโฟลเดอร์โปรเจกต์และระบุชื่อโฮสต์ของ VM เป็นอาร์กิวเมนต์ อย่าเผยแพร่หรือ commit ไฟล์ private key

## Local mock lab: requirements only

Use the mock stack in `backend/`, `db/`, `frontend/`, and `proxy/` to practice deployment. Treat the following as acceptance criteria; no deployment walkthrough is provided here.

- Database name: `int504_lab`. MySQL root password: `Int504Lab_2026`.
- MySQL host port: `3307`. The SQL initialization files, including `db/03-class-schedule.sql`, must initialize the database on first startup; `deployment_check` should contain two rows and `class_schedule` should contain exactly five mock courses.
- The frontend must be available at `http://localhost:8080/`.
- `GET http://localhost:8080/api/status` must return `{"status":"ready"}`.
- The frontend must display the backend status.
- The frontend must display all five schedule rows with section, course, day, time, classroom, and instructor. `GET /api/schedule` must return those records from MySQL.
- Preserve the local routes while also serving the frontend and API under TEAM-PATH `/intproj26/ip26-pulse/`.
- HTTPS must be available on port `8443` using a self-signed certificate for `localhost`. Nginx expects the certificate and key at `/etc/nginx/certs/selfsigned.crt` and `/etc/nginx/certs/selfsigned.key`.
- Keep generated credentials and private keys out of version control.

Run the automated acceptance checks from PowerShell after starting the stack:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\test-deployment.ps1
```

The script reports each check as PASS or FAIL and exits with code `0` on success or `1` on failure. It checks the running services, Nginx configuration, required HTTP/HTTPS routes, API responses, schedule table markup, and seeded database rows; it does not start or modify the stack.

MySQL runs initialization files only when creating a fresh data volume. On an existing mock database, the schedule SQL file can be applied again because its table creation and course seed are idempotent.

## What the actual course project does

- ใน repository โปรเจกต์จริง `compose.yaml` ใช้เริ่ม MySQL, backend, frontend และ Nginx proxy containers
- On the first MySQL initialization of a fresh data volume, Compose mounts `db/schema.sql` and `db/seed.sql` into the MySQL image's initialization directory. MySQL runs them in filename order.
- The backend waits for the database health check. Its Dockerfile runs `node prisma/seed-session.js` before starting `node src/server.js`.
- The session seed generates 1181 sessions. If it finds 1181 already present, it skips generation.
- The proxy Dockerfile copies `proxy/40-gen-cert.sh` into Nginx's startup scripts. When the proxy container starts, that script creates a self-signed certificate inside the container if the certificate file is missing.
- The current `proxy/nginx.conf` has the team path written literally. It proxies the API path to the backend and other requests below the team path to the frontend.

There is no `npm run seed --default` command in the current project. The database and session seeding happen through the Compose/MySQL initialization and backend startup described above.

## 1. Prepare the VM

Use the Linux VM assigned for your deployment. Install Git, Docker Engine, and the Docker Compose plugin. Ensure the VM firewall permits inbound TCP ports 80 and 443. Do not expose MySQL port 3306 or backend port 3000 to the public internet unless your course specifically requires it.

The current Compose file publishes 3306 and 3000 on the host. Restrict those ports with the VM/cloud firewall, or adjust the Compose configuration for your approved deployment.

The current `compose.yaml` also contains a development database password in more than one place. Do not expose a deployment using that unchanged credential to an untrusted network. If you change it, update the MySQL environment, the database health check, and the backend `DATABASE_URL` consistently.

## 2. Clone the correct branch

```sh
git clone <REPOSITORY-URL>
cd <PROJECT-DIRECTORY>
git branch -a
git switch Main
git pull origin Main
```

Use the exact branch spelling shown by `git branch -a` (`Main` or `main`). Confirm that the commit you intend to deploy is present on the required branch.

## 3. Check team path and Keycloak client

The current Nginx configuration contains:

```text
/intproj26/ip26-pulse/
```

If the course assigned a different TEAM-PATH, update every occurrence of the old path in `proxy/nginx.conf` to the assigned path. Keep the leading `/intproj26/` and ensure the location rules keep their trailing slash.

TEAM-PATH and TEAM-CODE/Keycloak client ID are separate settings. In this mock project, both currently use `ip26-pulse`: the path is `/intproj26/ip26-pulse/`, the Keycloak client ID is configured in `frontend/public/modules/auth.js`, and Compose passes `TEAM=ip26-pulse` to the backend. The current mock backend does not yet use `TEAM`. Change these values only if the course assigns different ones.

The `backend/.env` file is for running the backend outside Compose. The current Compose file supplies `DATABASE_URL` to the backend container using the Compose service hostname `db`; `localhost` inside a container would refer to that container, not the database.

## 4. HTTPS certificate options

### Option A: automatic self-signed certificate for a trial

The existing `proxy/40-gen-cert.sh` generates `selfsigned.crt` and `selfsigned.key` inside the proxy container on startup if the certificate does not exist. Compose sets `CERT_HOST` to `ip26-pulse` by default; set `CERT_HOST` to the exact VM hostname used in the URL before starting the proxy. This certificate is self-signed, so browsers or test runners may still reject it.

### Option B: provide a certificate for the VM hostname

Use a certificate trusted and accepted for the VM hostname when required by the course. If using a temporary self-signed certificate for a local trial, generate it on the VM before starting Compose:

```sh
HOST="$(hostname -f)"
mkdir -p proxy/certs
openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout ./proxy/certs/selfsigned.key \
  -out ./proxy/certs/selfsigned.crt \
  -subj "/CN=${HOST}" \
  -addext "subjectAltName=DNS:${HOST},DNS:$(hostname)"
chmod 600 proxy/certs/selfsigned.key
chmod 644 proxy/certs/selfsigned.crt
```

The helper `proxy/create-self-signed-cert.sh.example` in this kit creates the same files; run it from the project root with `sh <path-to-helper> <VM-HOST>`.

Add `proxy/certs/` to the project's `.gitignore` before generating or copying a private key. Never commit or share the private key.

To make Nginx use the host certificate files, copy `compose.override.yaml.example` from this kit to `compose.override.yaml` in the project root. Compose automatically merges that override file. The certificate files must exist before startup because the override mounts the directory read-only; the existing startup script skips generation when the mounted certificate exists.

## 5. Validate and start the project

From the project root:

```sh
docker compose config
docker compose up --build -d
docker compose ps
docker compose logs --tail=100 db
docker compose logs --tail=100 backend
docker compose logs --tail=100 proxy
```

Wait for the database health check and inspect logs for SQL errors, the session seed result, and the backend listening message.

Open:

```text
https://<VM-HOST>/intproj26/<TEAM-PATH>/
```

Check the public health endpoint:

```sh
curl -k -i "https://<VM-HOST>/intproj26/<TEAM-PATH>/api/v1/health"
```

`-k` skips certificate validation and is only useful for a temporary self-signed trial. It does not prove that HTTPS is trusted or ready for the course test runner.

## 6. Check database rows and seeds

Connect interactively so the password is prompted instead of written in shell history:

```sh
docker compose exec db mysql -uroot -p ip26pulse
```

Then run:

```sql
SHOW TABLES;
SELECT COUNT(*) FROM courses;
SELECT COUNT(*) FROM courses_schedule;
SELECT COUNT(*) FROM sessions;
```

Exit with `exit`. For the released data, the generated `sessions` table should contain 1181 rows.

If base tables are missing or empty, read the `db` logs first. MySQL initialization scripts run only on a fresh data volume; rebuilding the backend or rerunning `docker compose up` does not rerun `db/schema.sql` or `db/seed.sql`.

If the base data exists but sessions are missing, the backend normally generates them at startup. You can manually run the session generator after confirming the base data is correct:

```sh
docker compose exec backend node prisma/seed-session.js
```

Do not manually run `db/schema.sql` on a database with data: it contains destructive table drops. Do not blindly rerun `db/seed.sql` either; repeated inserts can fail on duplicate IDs.

## 7. Restart and reset

Restart while keeping database data:

```sh
docker compose down
docker compose up --build -d
```

`docker compose down -v` removes the Compose database volume and all stored data. Use it only on a disposable VM after confirming that a reset is intended and permitted. Never use it on a shared or valuable database.

## Troubleshooting checklist

- `docker compose ps`: are all four containers running?
- `docker compose logs db`: did the database initialize and become healthy?
- `docker compose logs backend`: did Prisma connect, did session generation finish, and did Express start?
- `docker compose logs proxy`: can Nginx read its certificate and load its configuration?
- Does the path in `proxy/nginx.conf` exactly match the assigned TEAM-PATH?
- Does the VM hostname match the certificate and the Keycloak redirect URI configuration?
- Did the VM firewall allow 80/443?
- If rows are missing, check whether the database volume already existed; MySQL init scripts do not run again on an existing volume.

Use this guide only during an authorized deployment or practice. For the exam, follow the instructor's current TEAM-PATH, TEAM-CODE, certificate, branch, and VM instructions.
