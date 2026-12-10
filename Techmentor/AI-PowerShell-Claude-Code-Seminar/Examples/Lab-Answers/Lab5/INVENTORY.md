# INVENTORY.md (mechanical baseline)

Built by Build-Inventory.ps1 from the syntax of 36 scripts in: Active Directory, Office365, MDE, WDS, Veeam. Purpose = the script's first comment line. Risk: High = a secret in the file, Medium = uses something retired, Low = neither. Claude's version (Lab 5) should explain purpose and risk better than this.

| Risk | Folder | File | Lines | Purpose (first comment) | Touches | Retired things it uses | Secrets in code |
|---|---|---|---|---|---|---|---|
| High | Active Directory | CyberDefense_ForcePasswordResetAllAccountsAD.ps1 | 19 | Import the Active Directory module | AD |  | yes, line 5 |
| High | Active Directory | Weekly-Health-Report.ps1 | 126 | Simple Weekly Active Directory Health Report | AD, SMTP | Get-Service -ComputerName | yes, line 109 |
| High | Veeam | Install-Veeam-HyperV.ps1 | 472 | > | Graph, Veeam | Get-WmiObject | yes, line 160 |
| High | WDS | WDS_Weekly_Status.ps1 | 146 | Report information | AD, SMTP | Send-MailMessage, Get-Service -ComputerName | yes, line 125 |
| Medium | Active Directory | Missing_AD_Subnets_Report.ps1 | 409 | > | AD, SMTP | Send-MailMessage | no |
| Medium | Active Directory | MONITOR-ADG.ps1 | 894 | > | AD, SMTP | Send-MailMessage | no |
| Medium | MDE | MDE_DUO_Daily_Compliance_Report.ps1 | 181 | Script to Check if critical Security Services are running | AD, SMTP | Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product | no |
| Medium | Office365 | ATP Licensing Provisioning Check.ps1 | 52 | The Output will be written to this file in the current working directory |  | MSOnline | no |
| Medium | Office365 | ATP-DailyLicenseReportCheck.ps1 | 3 |  |  | MSOnline | no |
| Medium | Office365 | ATP-LicenseCheckandCleanup.ps1 | 30 | Remove ATP LIcenses from EXTERNAL Users that should have it |  | MSOnline | no |
| Medium | Office365 | Get-WindowsAutoPilotInfo-Wrapper.ps1 | 29 | Workaround for get-windowsautopilotinfo not working | Intune | Microsoft.Graph.Intune | no |
| Medium | Office365 | IntuneBulkDeviceWipe_Caution.ps1 | 35 |  | Intune | Microsoft.Graph.Intune | no |
| Medium | Office365 | IntuneGetallcommandsGraphAPI.ps1 | 25 |  | Intune | Microsoft.Graph.Intune | no |
| Medium | Office365 | IntuneSyncAllDevices.ps1 | 32 |  | Intune | Microsoft.Graph.Intune | no |
| Medium | Veeam | Veeam-WeeklyBackupAudit-Hyper-V-Report.ps1 | 134 | Initial Script written by Tom Sightler for VMWare | Veeam, SMTP | Send-MailMessage | no |
| Medium | Veeam | Veeam-WeeklyDR-GHOST-Audit-Hyper-V-Report.ps1 | 166 | Initial Script written by Tom Sightler for VMWare | Veeam, SMTP | Send-MailMessage | no |
| Medium | Veeam | Veeam-WeeklyDRAudit-Hyper-V-Report.ps1 | 155 | Initial Script written by Tom Sightler for VMWare | Veeam, SMTP | Send-MailMessage | no |
| Low | Active Directory | DisableStrictNameChecking.ps1 | 8 |  | Registry |  | no |
| Low | Active Directory | FindNewlyCreatedUsersinAD.ps1 | 16 | Define the number of days to search for newly created users | AD |  | no |
| Low | Active Directory | Fix Defender Identity NPCAP Sensor reinstall.ps1 | 14 | Fix  NPCAP errors in Defender Identity during reinstallation |  |  | no |
| Low | Active Directory | GMSA_ScheduledTask_MonitorADG.ps1 | 8 | Steps to Register a GMSA as a scheduled task |  |  | no |
| Low | Active Directory | GroupPolicyClientHealthReport.ps1 | 25 | Get date relative to the number of hours you want to review |  |  | no |
| Low | Active Directory | Invoke-AdReplication_AllDCs.ps1 | 26 | Function to replicate and converge Active Directory replication across all domain controllers | AD |  | no |
| Low | Active Directory | MONITOR-ADG-ScheduledTaskSetup.ps1 | 6 |  |  |  | no |
| Low | Active Directory | OrganizeComputersbyOS.ps1 | 51 | > | AD |  | no |
| Low | Active Directory | Set-ADComputerTimeZone.ps1 | 316 | > | AD |  | no |
| Low | Active Directory | UltimateADHCwithTestimo.ps1 | 37 |  |  |  | no |
| Low | Office365 | 802.1xconfig.ps1 | 150 | Setting some parameters to make this work for intune. | Intune, Registry |  | no |
| Low | Office365 | ATP-DailyReport-Safelinks-Malware.ps1 | 26 | Connect to Office 365 |  |  | no |
| Low | Office365 | CheckMailboxmoves.ps1 | 9 | Connect to Office 365 |  |  | no |
| Low | Office365 | ExchangeOnline-Fix50GBQuotato100GB.ps1 | 23 | fix for users getting up to full 10 GB on E3 License | Exchange |  | no |
| Low | Office365 | IntuneDevice-PostConfig-802.1x.ps1 | 150 | Setting some parameters to make this work for intune. | Intune, Registry |  | no |
| Low | Office365 | IntuneDeviceManagement.ps1 | 674 | Updated Intune Device Management Script | Graph, Intune, SMTP |  | no |
| Low | Veeam | Veeam-BuildScriptforDataON5212-BackupandReplicaServer.ps1 | 170 | Build Script for DataON 5212 Veeam Backup Repository and Replica Target | Hyper-V, Veeam, Registry |  | no |
| Low | Veeam | Veeam-CreateAllBackup-ReplicaJobs.ps1 | 1228 | > | Veeam |  | no |
| Low | Veeam | Veeam-RestartWanAccelServices.ps1 | 24 |  | Veeam |  | no |
