\getenv sample_role AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME
\getenv object_id SAMPLE_ENTRA_OBJECT_ID
\getenv tenant_id SAMPLE_ENTRA_TENANT_ID

BEGIN;
SELECT pg_advisory_xact_lock(hashtext('spring-cloud-azure-sample:' || :'sample_role'));

SELECT EXISTS (
    SELECT 1 FROM pg_roles WHERE rolname::text = :'sample_role'
) AS role_exists,
EXISTS (
    SELECT 1 FROM pg_catalog.pgaadauth_list_principals(false)
        AS principal(rolename, principaltype, objectid, tenantid, ismfa, isadmin)
    JOIN pg_roles AS role ON role.rolname = principal.rolename
    WHERE principal.rolename::text = :'sample_role'
      AND lower(principal.objectid) = lower(:'object_id')
      AND lower(principal.tenantid) = lower(:'tenant_id')
      AND principal.principaltype = 'user'
      AND principal.isadmin = 0
      AND role.rolcanlogin AND NOT role.rolsuper
      AND NOT role.rolcreaterole AND NOT role.rolcreatedb
) AS role_matches
\gset

\if :role_exists
    \if :role_matches
        \echo Reusing existing non-admin Entra role.
    \else
        DO $$ BEGIN
            RAISE EXCEPTION 'The requested PostgreSQL role already exists but is not a matching non-admin Entra user. Choose a different role name.';
        END $$;
    \endif
\else
    SELECT * FROM pg_catalog.pgaadauth_create_principal_with_oid(
        :'sample_role', :'object_id', 'user', false, false);
\endif
COMMIT;