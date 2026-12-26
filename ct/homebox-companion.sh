#!/usr/bin/env bash
# Fetch install/ and ct/ scripts from this repo; the framework itself comes from community-scripts/core
export COMMUNITY_SCRIPTS_URL="${COMMUNITY_SCRIPTS_URL:-https://raw.githubusercontent.com/kurtislanderson/CustomScripts-ProxmoxVE/main}"
source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")

# Copyright (c) 2026 Kurt Anderson
# Author: Kurt Anderson
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/Duelion/homebox-companion

# App Default Values
APP="Homebox-Companion" # lowercased, must match the ct/ and install/ filenames
var_tags="${var_tags:-inventory,ai}"
var_cpu="${var_cpu:-4}"
var_ram="${var_ram:-4096}"
var_disk="${var_disk:-8}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_unprivileged="${var_unprivileged:-1}"

# App Output & Base Settings
header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -d /opt/homebox-companion ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  if check_for_gh_release "homebox-companion" "Duelion/homebox-companion"; then
    # Ensure runtimes are current before rebuilding
    PYTHON_VERSION="3.14" setup_uv
    NODE_VERSION="26" setup_nodejs

    msg_info "Stopping Service"
    systemctl stop homebox-companion
    msg_ok "Stopped Service"

    # CLEAN_INSTALL wipes the target dir except the CLEAN_INSTALL_KEEP paths
    # fetch_and_deploy_gh_release manages its own msg_info/msg_ok output
    CLEAN_INSTALL=1 CLEAN_INSTALL_KEEP="data .env" fetch_and_deploy_gh_release "homebox-companion" "Duelion/homebox-companion" "tarball" "latest" "/opt/homebox-companion"

    # Rebuild frontend
    msg_info "Building Frontend"
    cd /opt/homebox-companion/frontend
    $STD npm ci
    $STD npm run build
    mkdir -p /opt/homebox-companion/server/static
    $STD cp -r /opt/homebox-companion/frontend/build/* /opt/homebox-companion/server/static/
    msg_ok "Built Frontend"

    # Reinstall Python deps
    msg_info "Installing Python Dependencies"
    cd /opt/homebox-companion
    $STD uv sync --no-dev
    msg_ok "Installed Python Dependencies"

    # .env can hold an API key; older installs created it world-readable
    [[ -f /opt/homebox-companion/.env ]] && chmod 600 /opt/homebox-companion/.env

    # Regenerate start script (ensures it matches current version)
    msg_info "Creating Start Script"
    cat <<'EOF' >/opt/homebox-companion/start.sh
#!/bin/bash
set -a
source /opt/homebox-companion/.env
set +a
cd /opt/homebox-companion
exec /usr/local/bin/uv run --no-dev python -m server.app
EOF
    chmod +x /opt/homebox-companion/start.sh
    msg_ok "Created Start Script"

    msg_info "Starting Service"
    systemctl start homebox-companion
    msg_ok "Started Service"
    msg_ok "Updated successfully!"
  fi
  exit
}

start
build_container
description

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW} Access it using the following URL:${CL}"
echo -e "${TAB}${GATEWAY}${BGN}http://${IP}:8000${CL}"
