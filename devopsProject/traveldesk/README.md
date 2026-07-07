# TravelDesk DevOps

Multi-tenant corporate hotel booking platform — DevOps assessment submission.

**Stack:** Terraform · AWS · Docker Compose · PostgreSQL 15 · GitHub Actions · Bash

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Repository Structure](#2-repository-structure)
3. [Part 1 & 2 — Terraform Infrastructure](#3-part-1--2--terraform-infrastructure)
4. [Part 3 — GitHub Actions CI](#4-part-3--github-actions-ci)
5. [Part 4 — Local Database Setup](#5-part-4--local-database-setup)
6. [Part 5 — Seed Data and Index](#6-part-5--seed-data-and-index)
7. [Part 6 — Backup and Restore](#7-part-6--backup-and-restore)
8. [Full End-to-End Test Run](#8-full-end-to-end-test-run)
9. [Teardown and Cleanup](#9-teardown-and-cleanup)
10. [Troubleshooting](#10-troubleshooting)

---

## 1. Prerequisites

Install all tools before starting.

### Terraform

```bash
# macOS (Homebrew)
brew tap hashicorp/tap
brew install hashicorp/tap/terraform

# Verify
terraform version
# Expected: Terraform v1.6.x or higher
```

### Docker and Docker Compose

```bash
# macOS — install Docker Desktop from https://www.docker.com/products/docker-desktop/
# Docker Compose is bundled with Docker Desktop

# Verify
docker --version
docker compose version
# Expected: Docker version 24.x+, Docker Compose version v2.x+
```

### PostgreSQL client tools (pg_dump, psql)

Required only for backup and restore scripts. Not needed for Docker Compose steps.

```bash
# macOS
brew install libpq
echo 'export PATH="/usr/local/opt/libpq/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc

# Ubuntu / Debian
sudo apt-get update && sudo apt-get install -y postgresql-client

# Verify
psql --version
pg_dump --version
# Expected: psql (PostgreSQL) 15.x
```

---

## 2. Repository Structure

```
traveldesk/
├── infra/
│   ├── modules/
│   │   ├── network/        # VPC, subnets, IGW, NAT gateway, route tables
│   │   ├── ecs/            # ALB, ECS Fargate cluster + service, IAM roles
│   │   └── rds/            # RDS PostgreSQL, subnet group, security group
│   └── envs/
│       ├── dev/            # dev variables, tfvars, backend, main
│       └── prod/           # prod variables, tfvars, backend, main
├── db/
│   ├── migrations/
│   │   └── 001_create_tables.sql   # schema + indexes
│   └── seeds/
│       └── seed.sql                # 120 bookings + ~216 events
├── scripts/
│   ├── backup.sh           # timestamped pg_dump
│   └── restore.sh          # drop + recreate + restore
├── .github/
│   └── workflows/
│       └── terraform.yml   # PR-triggered fmt/init/validate/plan
├── docker-compose.yml
├── .gitignore
└── README.md
```

---

## 3. Part 1 & 2 — Terraform Infrastructure

### Architecture

```
Internet
   │
   ▼
ALB  (public subnets — ap-south-1a, ap-south-1b)
   │   SG: inbound 80/443 from 0.0.0.0/0
   ▼
ECS Fargate  (private subnets — ap-south-1a, ap-south-1b)
   │   SG: inbound port 80 from ALB SG only
   ▼
RDS PostgreSQL  (private subnets)
       SG: inbound port 5432 from ECS SG only — no CIDR access
```

RDS is locked to the ECS security group using `security_groups = [ecs_sg_id]` in the ingress rule — not a CIDR range. Even other resources in the same VPC cannot reach RDS unless they carry the ECS security group.

### Environment Differences

| Setting                   | dev              | prod             |
|---------------------------|------------------|------------------|
| `db_instance_class`       | `db.t3.micro`    | `db.t3.medium`   |
| `allocated_storage`       | 20 GB            | 100 GB           |
| `backup_retention_period` | 7 days           | 30 days          |
| `deletion_protection`     | `false`          | `true`           |
| `multi_az`                | `false`          | `true`           |
| `desired_count` (ECS)     | 1                | 2                |
| `task_cpu`                | 256 (0.25 vCPU)  | 512 (0.5 vCPU)   |
| `task_memory`             | 512 MB           | 1024 MB          |

### Step 1 — Validate Terraform (dev environment)

```bash
cd infra/envs/dev

# Step 1a: Check formatting
terraform fmt -check -recursive
# Expected: no output = all files are correctly formatted

# Step 1b: Initialise without remote backend
terraform init -backend=false
# Expected: "Terraform has been successfully initialized!"

# Step 1c: Validate configuration
terraform validate
# Expected: "Success! The configuration is valid."

# Step 1d: Generate plan
terraform plan -refresh=false -var-file="terraform.tfvars"
# Expected: Plan output ending with "Plan: X to add, 0 to change, 0 to destroy."
# No errors = Terraform code is correct
```

### Step 2 — Validate Terraform (prod environment)

```bash
cd ../../envs/prod   # from infra/envs/dev
# OR from repo root:
cd infra/envs/prod

terraform fmt -check -recursive
terraform init -backend=false
terraform validate
terraform plan -refresh=false -var-file="terraform.tfvars"
# Expected: same clean output as dev, with prod-sized resources
```

Go back to the repo root after:

```bash
cd ../../..   # back to traveldesk/
```

> **Note on the S3 backend:** `backend.tf` in each env contains production S3 + DynamoDB state config. The `-backend=false` flag skips connecting to S3 for local validation. In a live deployment you would pre-create the S3 bucket and DynamoDB table, then run `terraform init` without the flag.

---

## 4. Part 3 — GitHub Actions CI

The workflow `.github/workflows/terraform.yml` runs on every Pull Request to `main` that touches files under `infra/`.

It runs **two parallel jobs** — `Plan — dev` and `Plan — prod` — each performing:

| Step | Command |
|---|---|
| Format check | `terraform fmt -check -recursive` |
| Init | `terraform init -backend=false` |
| Validate | `terraform validate` |
| Plan | `terraform plan -refresh=false -var-file="terraform.tfvars"` |

The plan output is **posted as a PR comment** and also **uploaded as a downloadable workflow artifact** (retained 7 days).

### Step 3 — Set up GitHub Actions

**3a. Push the repository to GitHub:**

```bash
git init
git add .
git commit -m "Initial commit: TravelDesk DevOps assessment"
git remote add origin https://github.com/<your-username>/traveldesk-devops.git
git push -u origin main
```

**3b. Add AWS credentials as GitHub Secrets:**

Go to your GitHub repository → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**

Add these two secrets:

| Secret name | Value |
|---|---|
| `AWS_ACCESS_KEY_ID` | Your AWS access key ID |
| `AWS_SECRET_ACCESS_KEY` | Your AWS secret access key |

**3c. Trigger the workflow:**

Create a feature branch, make any change to a file under `infra/`, and open a Pull Request targeting `main`:

```bash
git checkout -b test/trigger-ci
# Make a trivial change, e.g. add a blank line to infra/envs/dev/terraform.tfvars
git add infra/envs/dev/terraform.tfvars
git commit -m "ci: trigger terraform plan workflow"
git push origin test/trigger-ci
```

Then open a PR on GitHub. The workflow will run automatically and post plan output as a PR comment.

**3d. Verify workflow ran:**

- Go to the PR → check the comment from `github-actions[bot]` showing the plan table
- Go to the **Actions** tab → confirm both `Plan — dev` and `Plan — prod` jobs passed
- Download the plan artifacts from the workflow summary page

---

## 5. Part 4 — Local Database Setup

### Step 4 — Start PostgreSQL with Docker Compose

```bash
# From repo root (traveldesk/)
docker compose up -d
```

Docker Compose starts PostgreSQL 15 on port `5432`. On first boot, it automatically runs `db/migrations/001_create_tables.sql` via `docker-entrypoint-initdb.d`.

**Step 4a — Wait for the database to be healthy:**

```bash
docker compose ps
```

Expected output:

```
NAME                  IMAGE                COMMAND                  STATUS
traveldesk-postgres   postgres:15-alpine   "docker-entrypoint.s…"   Up (healthy)
```

If status shows `Up (health: starting)`, wait a few seconds and re-run. Do not proceed until status is `(healthy)`.

You can also watch the health check directly:

```bash
docker compose exec postgres pg_isready -U traveldesk -d traveldesk
# Expected: localhost:5432 - accepting connections
```

**Step 4b — Verify tables were created by the migration:**

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "\dt"
```

Expected:

```
              List of relations
 Schema |      Name      | Type  |   Owner
--------+----------------+-------+-----------
 public | booking_events | table | traveldesk
 public | hotel_bookings | table | traveldesk
(2 rows)
```

**Step 4c — Verify indexes were created:**

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "\di"
```

Expected output includes:

```
 idx_bookings_city_created_at   | hotel_bookings | btree | city, created_at
 idx_booking_events_booking_id  | booking_events | btree | booking_id
```

**Step 4d — Inspect the schema:**

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "\d hotel_bookings"
docker compose exec postgres psql -U traveldesk -d traveldesk -c "\d booking_events"
```

---

## 6. Part 5 — Seed Data and Index

### Step 5 — Load seed data

```bash
docker compose exec -T postgres psql -U traveldesk -d traveldesk < db/seeds/seed.sql
```

Expected output:

```
DO
NOTICE:  Seeded 120 bookings and approximately 216 booking events.
```

**Step 5a — Verify row counts:**

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk \
  -c "SELECT COUNT(*) AS total_bookings FROM hotel_bookings;"
```

Expected: `120`

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk \
  -c "SELECT COUNT(*) AS total_events FROM booking_events;"
```

Expected: approximately `216`

**Step 5b — Verify data distribution (cities, orgs, statuses):**

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "
SELECT city, COUNT(*) AS bookings
FROM hotel_bookings
GROUP BY city
ORDER BY bookings DESC;
"
```

Expected: Delhi has the most rows (~50), followed by the other 7 cities.

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "
SELECT status, COUNT(*) FROM hotel_bookings GROUP BY status ORDER BY status;
"
```

Expected: 5 distinct statuses — `cancelled`, `completed`, `confirmed`, `no_show`, `pending`.

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "
SELECT COUNT(DISTINCT org_id) AS orgs FROM hotel_bookings;
"
```

Expected: `5`

### Step 5c — Run the reporting query

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "
SELECT org_id, status, COUNT(*) AS bookings, SUM(amount) AS total_amount
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status
ORDER BY org_id, status;
"
```

Expected: rows grouping Delhi bookings from the last 30 days by org and status.

### Step 5d — Verify the index is used (EXPLAIN ANALYZE)

```bash
docker compose exec postgres psql -U traveldesk -d traveldesk -c "
EXPLAIN ANALYZE
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;
"
```

Expected: look for this line in the output:

```
Index Scan using idx_bookings_city_created_at on hotel_bookings
```

This confirms Postgres is using the composite index rather than a sequential scan.

### Index Strategy Explained

**Index created in `001_create_tables.sql`:**

```sql
CREATE INDEX idx_bookings_city_created_at ON hotel_bookings (city, created_at DESC);
```

**Why this index works for the query:**

The query filters on `city = 'delhi'` (equality) and `created_at >= NOW() - INTERVAL '30 days'` (range). In a composite B-tree index:

- **Equality column first (`city`):** Postgres jumps directly to the `delhi` section of the index — O(log n) lookup
- **Range column second (`created_at`):** Within the `delhi` section, it scans only entries newer than 30 days — ordered range scan

Reversing the order (`created_at, city`) would force a full range scan across all dates before filtering by city — far less selective.

`org_id` and `status` appear only in `GROUP BY`, not `WHERE`. Making this a covering index by adding them would eliminate a heap fetch but increases write amplification on every INSERT and UPDATE. For this data volume, the two-column index is the correct trade-off.

---

## 7. Part 6 — Backup and Restore

### Step 6 — Run a backup

```bash
./scripts/backup.sh
```

Expected output:

```
Starting backup of database 'traveldesk' on localhost:5432...
Backup complete.
  File : ./backups/traveldesk_20260707_143022.sql.gz
  Size : 12K
```

The script creates a timestamped, gzip-compressed dump in `backups/`.

Verify the file was created:

```bash
ls -lh backups/
# Expected: traveldesk_YYYYMMDD_HHMMSS.sql.gz
```

Override defaults using environment variables if your database uses different credentials:

```bash
DB_HOST=localhost \
DB_PORT=5432 \
DB_NAME=traveldesk \
DB_USER=traveldesk \
DB_PASSWORD=secret \
./scripts/backup.sh
```

### Step 7 — Restore from backup

```bash
# Automatically picks the latest backup file
./scripts/restore.sh
```

Or specify a file explicitly:

```bash
./scripts/restore.sh backups/traveldesk_20260707_143022.sql.gz
```

Expected output:

```
No backup file specified — using latest: ./backups/traveldesk_20260707_143022.sql.gz
Restoring from: ./backups/traveldesk_20260707_143022.sql.gz
Target database: traveldesk_restore on localhost:5432

Restore complete. Verifying row counts...

   table_name   | row_count
----------------+-----------
 booking_events |       216
 hotel_bookings |       120
(2 rows)

Spot-check: distinct cities and statuses in hotel_bookings
 city        | status    | count
-------------+-----------+-------
 ahmedabad   | cancelled |     2
 bangalore   | confirmed |     3
 ...

Restore verified successfully.
```

### Step 7a — Manual verification of the restored database

```bash
# Row counts
PGPASSWORD=secret psql -h localhost -U traveldesk -d traveldesk_restore \
  -c "SELECT COUNT(*) AS bookings FROM hotel_bookings;"
# Expected: 120

PGPASSWORD=secret psql -h localhost -U traveldesk -d traveldesk_restore \
  -c "SELECT COUNT(*) AS events FROM booking_events;"
# Expected: ~216

# All 8 cities present
PGPASSWORD=secret psql -h localhost -U traveldesk -d traveldesk_restore \
  -c "SELECT DISTINCT city FROM hotel_bookings ORDER BY city;"
# Expected: ahmedabad, bangalore, chennai, delhi, hyderabad, kolkata, mumbai, pune

# Indexes were restored
PGPASSWORD=secret psql -h localhost -U traveldesk -d traveldesk_restore \
  -c "\di"
# Expected: idx_bookings_city_created_at and idx_booking_events_booking_id present

# Foreign key integrity intact
PGPASSWORD=secret psql -h localhost -U traveldesk -d traveldesk_restore \
  -c "SELECT COUNT(*) FROM booking_events be
      JOIN hotel_bookings hb ON be.booking_id = hb.id;"
# Expected: same count as booking_events (all foreign keys resolve)
```

---

## 8. Full End-to-End Test Run

Run this complete sequence from the repo root to validate everything at once:

```bash
# ── DATABASE ─────────────────────────────────────────────────────────────────

# 1. Start PostgreSQL
docker compose up -d

# 2. Wait for healthy status
until [ "$(docker inspect --format='{{.State.Health.Status}}' traveldesk-postgres)" = "healthy" ]; do
  echo "Waiting for postgres..."; sleep 2
done
echo "Postgres is healthy"

# 3. Verify tables
docker compose exec postgres psql -U traveldesk -d traveldesk -c "\dt"

# 4. Load seed data
docker compose exec -T postgres psql -U traveldesk -d traveldesk < db/seeds/seed.sql

# 5. Verify counts
docker compose exec postgres psql -U traveldesk -d traveldesk \
  -c "SELECT 'hotel_bookings' AS tbl, COUNT(*) FROM hotel_bookings
      UNION ALL
      SELECT 'booking_events', COUNT(*) FROM booking_events;"

# 6. Run reporting query
docker compose exec postgres psql -U traveldesk -d traveldesk -c "
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;"

# 7. Verify index usage
docker compose exec postgres psql -U traveldesk -d traveldesk -c "
EXPLAIN ANALYZE
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;"

# ── BACKUP / RESTORE ─────────────────────────────────────────────────────────

# 8. Backup
./scripts/backup.sh

# 9. Restore and auto-verify
./scripts/restore.sh

# ── TERRAFORM ────────────────────────────────────────────────────────────────

# 10. Validate dev
(cd infra/envs/dev && terraform init -backend=false && terraform validate && terraform plan -refresh=false -var-file="terraform.tfvars")

# 11. Validate prod
(cd infra/envs/prod && terraform init -backend=false && terraform validate && terraform plan -refresh=false -var-file="terraform.tfvars")

echo ""
echo "All steps complete."
```

---

## 9. Teardown and Cleanup

### Stop the database (keep data)

```bash
docker compose stop
```

### Stop and remove containers (keep volume data)

```bash
docker compose down
```

### Full reset — remove containers AND volume data

```bash
docker compose down -v
```

This wipes `pgdata` so the next `docker compose up` starts with a fresh database and re-runs migrations.

### Remove backup files

```bash
rm -rf backups/
```

### Clean Terraform state

```bash
rm -rf infra/envs/dev/.terraform infra/envs/dev/.terraform.lock.hcl
rm -rf infra/envs/prod/.terraform infra/envs/prod/.terraform.lock.hcl
```

---

## 10. Troubleshooting

### `docker compose exec` fails with "no such service"

Make sure you are in the `traveldesk/` root directory where `docker-compose.yml` lives, not inside a subdirectory.

```bash
ls docker-compose.yml   # should exist
docker compose ps       # should show traveldesk-postgres
```

### Tables don't exist after `docker compose up`

The migration runs automatically only on the **first** boot of the volume. If the volume already exists from a previous run without the migration, destroy the volume and restart:

```bash
docker compose down -v
docker compose up -d
```

### `pg_dump: command not found`

Install the PostgreSQL client tools:

```bash
# macOS
brew install libpq
export PATH="/usr/local/opt/libpq/bin:$PATH"

# Ubuntu
sudo apt-get install -y postgresql-client
```

### `restore.sh` fails with "role does not exist"

The restore database (`traveldesk_restore`) is created by the script, but the `traveldesk` role must already exist. This role is created by `docker compose up`. Confirm the container is running before calling restore:

```bash
docker compose ps   # postgres must be Up (healthy)
```

### `terraform validate` fails with "provider not installed"

Run `terraform init -backend=false` before `validate`. The init step downloads the AWS provider plugin into `.terraform/`:

```bash
cd infra/envs/dev
terraform init -backend=false
terraform validate
```

### `terraform plan` shows unexpected diffs

Ensure you are using the correct `var-file`:

```bash
terraform plan -refresh=false -var-file="terraform.tfvars"
```

Without `-var-file`, Terraform will prompt for all variable values interactively.

### GitHub Actions workflow not triggering

- Confirm the PR targets the `main` branch (not `master`)
- Confirm at least one file under `infra/` was changed in the PR
- Confirm `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` secrets are set in the repository settings
