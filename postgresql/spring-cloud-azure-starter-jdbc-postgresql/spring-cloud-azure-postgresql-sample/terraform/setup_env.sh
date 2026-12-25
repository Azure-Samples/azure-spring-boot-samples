if [[ -z "${AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME-spring_sample}" ||
    $(printf '%s' "${AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME-spring_sample}" | wc -c) -gt 63 ]]; then
    echo "Error: set AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME to a role name of 1 to 63 UTF-8 bytes." >&2
    return 1 2>/dev/null || exit 1
fi

AZ_DATABASE_SERVER_NAME=$(terraform -chdir=./terraform output -raw azure_postgresql_server_name) &&
    AZ_DATABASE_NAME=$(terraform -chdir=./terraform output -raw azure_postgresql_server_database_name) &&
    [[ -n "$AZ_DATABASE_SERVER_NAME" && -n "$AZ_DATABASE_NAME" ]] || {
    echo "Error: missing PostgreSQL Terraform outputs." >&2
    return 1 2>/dev/null || exit 1
}
export AZ_DATABASE_SERVER_NAME AZ_DATABASE_NAME
export AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME="${AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME-spring_sample}"

echo AZ_DATABASE_SERVER_NAME=$AZ_DATABASE_SERVER_NAME
echo AZ_DATABASE_NAME=$AZ_DATABASE_NAME
echo AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME=$AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME
