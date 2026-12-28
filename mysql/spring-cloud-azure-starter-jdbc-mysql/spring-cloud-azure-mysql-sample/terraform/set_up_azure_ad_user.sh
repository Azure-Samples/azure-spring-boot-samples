if ! command -v mysql >/dev/null 2>&1; then
    echo "Error: mysql command not found. Install the MySQL command-line client and add its directory to PATH (see README.md)." >&2
    return 1 2>/dev/null || exit 1
fi

echo "Set up environment variables..."

if ! AZ_RESOURCE_GROUP=$(terraform -chdir=./terraform output -raw resource_group_name) ||
    ! AZ_DATABASE_SERVER_NAME=$(terraform -chdir=./terraform output -raw azure_mysql_server_name) ||
    ! AZ_DATABASE_NAME=$(terraform -chdir=./terraform output -raw azure_mysql_server_database_name) ||
    ! AZ_USER_IDENTITY_NAME=$(terraform -chdir=./terraform output -raw user_assigned_identity) ||
    ! NON_ADMIN_USERNAME=$(terraform -chdir=./terraform output -raw aad_user_name) ||
    [[ -z "$AZ_RESOURCE_GROUP" || -z "$AZ_DATABASE_SERVER_NAME" || -z "$AZ_DATABASE_NAME" ||
       -z "$AZ_USER_IDENTITY_NAME" || -z "$NON_ADMIN_USERNAME" ]]; then
    echo "Error: missing MySQL Terraform outputs." >&2
    return 1 2>/dev/null || exit 1
fi

if ! ADMIN_USERNAME=$(az ad signed-in-user show --query userPrincipalName --output tsv) ||
    ! ADMIN_USER_OBJECTID=$(az ad signed-in-user show --query id --output tsv) ||
    [[ -z "${ADMIN_USERNAME%$'\r'}" || -z "${ADMIN_USER_OBJECTID%$'\r'}" ]]; then
    echo "Error: unable to resolve the signed-in Microsoft Entra user." >&2
    return 1 2>/dev/null || exit 1
fi
ADMIN_USERNAME=${ADMIN_USERNAME%$'\r'}
ADMIN_USER_OBJECTID=${ADMIN_USER_OBJECTID%$'\r'}

echo "Assign the identity to the MySQL server..."

if ! az mysql flexible-server identity assign \
    --resource-group "$AZ_RESOURCE_GROUP" \
    --server-name "$AZ_DATABASE_SERVER_NAME" \
    --identity "$AZ_USER_IDENTITY_NAME"; then
    echo "Error: unable to assign the server identity." >&2
    return 1 2>/dev/null || exit 1
fi

echo "Set the Microsoft Entra ID admin user..."

if ! az mysql flexible-server ad-admin create \
    --resource-group "$AZ_RESOURCE_GROUP" \
    --server-name "$AZ_DATABASE_SERVER_NAME" \
    --display-name "$ADMIN_USERNAME" \
    --object-id "$ADMIN_USER_OBJECTID" \
    --identity "$AZ_USER_IDENTITY_NAME"; then
    echo "Error: unable to configure the Microsoft Entra administrator." >&2
    return 1 2>/dev/null || exit 1
fi

echo "Add a non admin users for MySQL database..."

LOGIN_NAME=%%AZ_MYSQL_AD_NON_ADMIN_USERNAME%%
LOGIN_ID=%%AZ_MYSQL_AD_NON_ADMIN_USERID%%
DB_NAME=%%dbname%%

mysql_ssl_args=(--ssl-mode=VERIFY_IDENTITY)
if [ -n "${MYSQL_SSL_CA:-}" ]; then
    mysql_ssl_args+=(--ssl-ca="$MYSQL_SSL_CA")
fi

if ! mysql_token=$(az account get-access-token --resource-type oss-rdbms --output tsv --query accessToken); then
    echo "Error: unable to obtain a MySQL access token." >&2
    return 1 2>/dev/null || exit 1
fi
if [ -z "$mysql_token" ]; then
    echo "Error: Azure CLI returned an empty MySQL access token." >&2
    return 1 2>/dev/null || exit 1
fi

sed -e "s|$LOGIN_NAME|$NON_ADMIN_USERNAME|g" \
    -e "s|$LOGIN_ID|$ADMIN_USER_OBJECTID|g" \
    -e "s|$DB_NAME|$AZ_DATABASE_NAME|g" terraform/mysql_create_user.sql |
    MYSQL_PWD="$mysql_token" mysql "${mysql_ssl_args[@]}" -h "$AZ_DATABASE_SERVER_NAME.mysql.database.azure.com" \
        --user "$ADMIN_USERNAME" --enable-cleartext-plugin
pipeline_status=("${PIPESTATUS[@]}")
unset mysql_token
if [ "${pipeline_status[0]}" -ne 0 ]; then
    echo "Error: unable to prepare the MySQL user SQL." >&2
    return "${pipeline_status[0]}" 2>/dev/null || exit "${pipeline_status[0]}"
fi
if [ "${pipeline_status[1]}" -ne 0 ]; then
    return "${pipeline_status[1]}" 2>/dev/null || exit "${pipeline_status[1]}"
fi
