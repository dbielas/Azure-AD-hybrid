using './main.bicep'

param location = 'westus2'
param resourceGroupName = 'rg-hybrid-landing-zone'
param onPremAddressPrefix = '10.0.2.0/24'
param onPremGatewayIp = '203.0.113.10'
param firewallPrivateIp = '10.3.1.4'
param deployVpnGateway = true
param deployFirewall = true

// Supply vpnSharedKey securely at deployment time rather than committing secrets:
//   az deployment sub create --location westus2 --template-file iac/main.bicep --parameters iac/main.bicepparam --parameters vpnSharedKey='<PSK>'
