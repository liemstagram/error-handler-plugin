#!/usr/bin/env bash
# deploy.sh — publish the error-handler-plugin to Anypoint Exchange
#
# Required environment variables:
#   ANYPOINT_ORG_ID       Your Anypoint Platform organization UUID
#   ANYPOINT_USERNAME     Anypoint username (or use connected-app credentials)
#   ANYPOINT_PASSWORD     Anypoint password / client secret   (SECURE)
#
# Usage:
#   ANYPOINT_ORG_ID=<uuid> ANYPOINT_USERNAME=<u> ANYPOINT_PASSWORD=<p> ./scripts/deploy.sh [version]

set -euo pipefail

VERSION="${1:-}"

# --- Validate required env vars -----------------------------------------------
for var in ANYPOINT_ORG_ID ANYPOINT_USERNAME ANYPOINT_PASSWORD; do
  if [[ -z "${!var:-}" ]]; then
    echo "ERROR: Required environment variable '$var' is not set." >&2
    exit 1
  fi
done

# --- Resolve version -----------------------------------------------------------
if [[ -z "$VERSION" ]]; then
  VERSION=$(grep -m1 '<version>' pom.xml | sed 's/.*<version>\(.*\)<\/version>.*/\1/' | tr -d '[:space:]')
  echo "Deploying version: $VERSION (from pom.xml)"
else
  echo "Deploying version: $VERSION (override)"
fi

# --- Deploy -------------------------------------------------------------------
mvn deploy \
  -Danypoint.org.id="${ANYPOINT_ORG_ID}" \
  -Danypoint.username="${ANYPOINT_USERNAME}" \
  -Danypoint.password="${ANYPOINT_PASSWORD}" \
  -DskipTests \
  --batch-mode

echo ""
echo "Deployment complete. Asset published to:"
echo "  https://anypoint.mulesoft.com/exchange/${ANYPOINT_ORG_ID}/error-handler-plugin/${VERSION}/"
echo ""
echo "REMINDER: Delete the previous asset version from Exchange within 7 days"
echo "if you are re-deploying the same version number."
