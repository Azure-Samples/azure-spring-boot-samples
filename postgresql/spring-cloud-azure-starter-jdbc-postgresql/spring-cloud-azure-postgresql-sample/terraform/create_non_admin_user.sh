echo "Creating users for PostgreSQL database."

(
    if ! command -v psql >/dev/null 2>&1; then
        echo "Error: psql not found. Install the PostgreSQL client and add it to PATH." >&2
        exit 1
    fi

    role=${AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME-spring_sample}
    if [[ -z "$role" || $(printf '%s' "$role" | wc -c) -gt 63 ]]; then
        echo "Error: set AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME to a role name of 1 to 63 UTF-8 bytes." >&2
        exit 1
    fi

    admin_username=$(terraform -chdir=./terraform output -raw aad_admin_user_name) || exit
    server=$(terraform -chdir=./terraform output -raw azure_postgresql_server_name) || exit
    resource_group=$(terraform -chdir=./terraform output -raw resource_group_name) || exit
    if [[ -z "$admin_username" || -z "$server" || -z "$resource_group" ]]; then
        echo "Error: missing PostgreSQL Terraform outputs." >&2
        exit 1
    fi

    tenant=$(az postgres flexible-server show -g "$resource_group" -n "$server" --query authConfig.tenantId -o tsv) || exit
    cli_tenant=$(az account show --query tenantId -o tsv) || exit
    tenant=${tenant%$'\r'}
    if [[ -z "$tenant" || "$tenant" != "${cli_tenant%$'\r'}" ]]; then
        echo "Error: sign in to Azure CLI in the PostgreSQL server's Entra tenant." >&2
        exit 1
    fi
    object_id=$(az ad signed-in-user show --query id -o tsv) || exit
    object_id=${object_id%$'\r'}
    if [[ ! "$object_id" =~ ^[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}$ ]]; then
        echo "Error: Azure CLI did not return a valid Entra user object ID." >&2
        exit 1
    fi

    token=$(az account get-access-token --resource-type oss-rdbms --output tsv --query accessToken) || exit
    token=${token%$'\r'}
    if [[ -z "$token" ]]; then
        echo "Error: Azure CLI returned an empty PostgreSQL access token." >&2
        exit 1
    fi

    AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME="$role" SAMPLE_ENTRA_OBJECT_ID="$object_id" SAMPLE_ENTRA_TENANT_ID="$tenant" \
        PGPASSWORD="$token" PGSSLMODE=verify-full PGSSLROOTCERT="${PGSSLROOTCERT:-system}" PGCONNECT_TIMEOUT=10 PGCLIENTENCODING=UTF8 \
        psql -X --no-password -v ON_ERROR_STOP=1 -h "$server.postgres.database.azure.com" \
        -U "$admin_username" -d postgres -p 5432 -f terraform/postgresql_create_user.sql
)
