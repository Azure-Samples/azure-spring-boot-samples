if (-not (Get-Command mysql -ErrorAction SilentlyContinue)) {
    throw "mysql not found. Install the MySQL client and add it to PATH."
}

function Get-MySqlTerraformOutput($name) {
    $value = terraform -chdir=terraform output -raw $name
    if ($LASTEXITCODE -ne 0 -or -not $value) { throw "Missing MySQL Terraform output: $name." }
    $value
}

$resourceGroup = Get-MySqlTerraformOutput resource_group_name
$server = Get-MySqlTerraformOutput azure_mysql_server_name
$database = Get-MySqlTerraformOutput azure_mysql_server_database_name
$identity = Get-MySqlTerraformOutput user_assigned_identity
$username = Get-MySqlTerraformOutput aad_user_name
$admin = az ad signed-in-user show --query userPrincipalName --output tsv
if ($LASTEXITCODE -ne 0 -or -not $admin) { throw "Unable to resolve the signed-in Microsoft Entra username." }
$objectId = az ad signed-in-user show --query id --output tsv
if ($LASTEXITCODE -ne 0 -or -not $objectId) { throw "Unable to resolve the signed-in Microsoft Entra object ID." }

$sql = (Get-Content -Raw -ErrorAction Stop "$PSScriptRoot\mysql_create_user.sql").
    Replace('%%AZ_MYSQL_AD_NON_ADMIN_USERNAME%%', $username).
    Replace('%%AZ_MYSQL_AD_NON_ADMIN_USERID%%', $objectId).
    Replace('%%dbname%%', $database)

az mysql flexible-server identity assign --resource-group $resourceGroup --server-name $server --identity $identity
if ($LASTEXITCODE -ne 0) { throw "Unable to assign the server identity." }
az mysql flexible-server ad-admin create --resource-group $resourceGroup --server-name $server `
    --display-name $admin --object-id $objectId --identity $identity
if ($LASTEXITCODE -ne 0) { throw "Unable to configure the Microsoft Entra administrator." }

$sslArgs = @('--ssl-mode=VERIFY_IDENTITY')
if ($env:MYSQL_SSL_CA) { $sslArgs += "--ssl-ca=$env:MYSQL_SSL_CA" }
$token = az account get-access-token --resource-type oss-rdbms --output tsv --query accessToken
if ($LASTEXITCODE -ne 0 -or -not $token) { throw "Unable to obtain a MySQL access token from Azure CLI." }

$previousPassword = $env:MYSQL_PWD
try {
    $env:MYSQL_PWD = $token
    $sql | mysql @sslArgs -h "$server.mysql.database.azure.com" --user $admin --enable-cleartext-plugin
    if ($LASTEXITCODE -ne 0) { throw "MySQL user initialization failed (mysql exit $LASTEXITCODE)." }
} finally {
    if ($null -eq $previousPassword) {
        Remove-Item Env:MYSQL_PWD
    } else {
        $env:MYSQL_PWD = $previousPassword
    }
}
