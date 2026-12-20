#!/usr/bin/env bash
set -euo pipefail

if ! command -v sqlx >/dev/null; then
  echo >&2 "Error: sqlx is not installed. Install it with:"
  echo >&2 "    cargo install sqlx-cli --no-default-features --features rustls,postgres"
  exit 1
fi

# Use the value from the environment if set, otherwise the default
DB_PORT="${DB_PORT:=5432}"
SUPERUSER="${SUPERUSER:=postgres}"
SUPERUSER_PWD="${SUPERUSER_PWD:=password}"
APP_USER="${APP_USER:=app}"
APP_USER_PWD="${APP_USER_PWD:=secret}"
APP_DB_NAME="${APP_DB_NAME:=newsletter}"
CONTAINER_NAME="${CONTAINER_NAME:=newsletter-postgres}"

# Set SKIP_DOCKER=1 when Postgres is already running (e.g. in CI)
if [[ -z "${SKIP_DOCKER:-}" ]]; then
  # The idle stopper shuts OrbStack down, and it does not start again by itself
  if [[ "$(orb status 2>/dev/null)" != "Running" ]]; then
    orb start
  fi

  NEW_CONTAINER=0
  if docker container inspect "${CONTAINER_NAME}" >/dev/null 2>&1; then
    # Reuse the existing container: its data and users are kept
    docker start "${CONTAINER_NAME}" >/dev/null
  else
    docker run \
      --env POSTGRES_USER="${SUPERUSER}" \
      --env POSTGRES_PASSWORD="${SUPERUSER_PWD}" \
      --health-cmd="pg_isready -U ${SUPERUSER} || exit 1" \
      --health-interval=1s \
      --health-timeout=5s \
      --health-retries=5 \
      --publish "127.0.0.1:${DB_PORT}":5432 \
      --detach \
      --name "${CONTAINER_NAME}" \
      postgres:18 -N 1000
    # ^ -N 1000 raises the connection limit, because tests open many connections
    NEW_CONTAINER=1
  fi

  until [[ "$(docker inspect -f '{{.State.Health.Status}}' "${CONTAINER_NAME}")" == "healthy" ]]; do
    echo >&2 "Postgres is still unavailable - sleeping"
    sleep 1
  done

  if (( NEW_CONTAINER )); then
    # The app connects as its own user, not the superuser
    docker exec "${CONTAINER_NAME}" psql -U "${SUPERUSER}" \
      -c "CREATE USER ${APP_USER} WITH PASSWORD '${APP_USER_PWD}';" \
      -c "ALTER USER ${APP_USER} CREATEDB;"
  fi
fi

echo >&2 "Postgres is up and running on port ${DB_PORT} - running migrations now!"

DATABASE_URL="postgres://${APP_USER}:${APP_USER_PWD}@localhost:${DB_PORT}/${APP_DB_NAME}"
export DATABASE_URL
sqlx database create
sqlx migrate run

echo >&2 "Postgres has been migrated, ready to go!"