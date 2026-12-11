<#
  Invoke-WebFarmTestChange.ps1 - LAB ONLY. Makes deliberate, unplanned "hot-fix in production" changes on a farm node
  so the Web Farm Tracker has something to catch, score and remediate.

  -Scenario Noncompliance  (default) misconfigures four sites; the Store stays as the compliant reference:
      DaveAI-Docs      directory browsing ON                         (WF-SEC-01, High)    web.config
      DaveAI-Intranet  detailed errors sent to remote clients        (WF-SEC-02, Medium)  web.config
      DaveAI-API       CORS Access-Control-Allow-Origin: *           (WF-SEC-04, High)    web.config
      DaveAI-API pool  rapid-fail protection OFF                     (WF-HLT-04, Low)     applicationHost.config
      DaveAI-Status    app pool runs as LocalSystem                  (WF-SEC-03, High)    applicationHost.config
      DaveAI-Status    request logging OFF                           (WF-SEC-06, Medium)  applicationHost.config
      server           directory browsing ON server-wide             (WF-SRV-08, High)    applicationHost.config
  -Scenario RogueFile      drops /debug.aspx into the Store (Critical: new server-side file in a web root)
  -Scenario ContentEdit    hand-edits the API health JSON and the Store pricing page (content drift)
  -Scenario StopPool       stops the Docs v2 app pool (health check failure, 503 on /v2/)
  -Scenario All            everything above
  -Scenario Revert         undoes RogueFile / ContentEdit / StopPool (compliance items are meant to be fixed with the tracker's -Fix)
#>
[CmdletBinding(SupportsShouldProcess)]
param([ValidateSet('Noncompliance', 'RogueFile', 'ContentEdit', 'StopPool', 'All', 'Revert')][string]$Scenario = 'Noncompliance', [string]$Server = 'lab00-dc')
$ErrorActionPreference = 'Stop'
$todo = if ($Scenario -eq 'All') { 'Noncompliance', 'RogueFile', 'ContentEdit', 'StopPool' } else { @($Scenario) }
if (-not $PSCmdlet.ShouldProcess($Server, "Apply test scenario(s): $($todo -join ', ')")) { return }
Invoke-Command -ComputerName $Server -ArgumentList (, $todo) -ScriptBlock {
  param($todo)
  $ErrorActionPreference = 'Stop'
  Import-Module WebAdministration
  $AH = 'MACHINE/WEBROOT/APPHOST'
  foreach ($s in $todo) {
    switch ($s) {
      'Noncompliance' {
        Set-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-Docs' -Filter 'system.webServer/directoryBrowse' -Name enabled -Value $true
        Set-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-Intranet' -Filter 'system.webServer/httpErrors' -Name errorMode -Value 'Detailed'
        Remove-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-API' -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -AtElement @{ name = 'Access-Control-Allow-Origin' }
        Add-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-API' -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -Value @{ name = 'Access-Control-Allow-Origin'; value = '*' }
        Set-ItemProperty 'IIS:\AppPools\DaveAI-APIPool' -Name failure.rapidFailProtection -Value $false
        Set-ItemProperty 'IIS:\AppPools\DaveAI-StatusPool' -Name processModel.identityType -Value LocalSystem
        Set-ItemProperty 'IIS:\Sites\DaveAI-Status' -Name logFile.enabled -Value $false
        Set-WebConfigurationProperty -PSPath $AH -Filter 'system.webServer/directoryBrowse' -Name enabled -Value $true
        'Noncompliance: Docs dir browsing, Intranet detailed errors, API CORS *, API pool rapid-fail off, Status pool LocalSystem + logging off, server-wide dir browsing'
      }
      'RogueFile' {
        Set-Content 'C:\inetpub\sites\shop\debug.aspx' "<%@ Page Language=`"C#`" %>`r`n<%-- LAB TEST FILE: harmless, prints server time. Placed to test unplanned-file detection. --%>`r`n<%= DateTime.Now %>`r`n" -Encoding UTF8
        'RogueFile: C:\inetpub\sites\shop\debug.aspx'
      }
      'ContentEdit' {
        $h = 'C:\inetpub\sites\api\v1\health.json'; (Get-Content $h -Raw).Replace('"version":"1.4.2"', '"version":"1.4.3-hotfix"') | Set-Content $h -NoNewline -Encoding UTF8
        $p = 'C:\inetpub\sites\shop\index.html'; (Get-Content $p -Raw).Replace('data-m="49" data-y="39">49<', 'data-m="59" data-y="49">59<') | Set-Content $p -NoNewline -Encoding UTF8
        'ContentEdit: API version bumped by hand, Team plan price changed 49 -> 59 on the Store'
      }
      'StopPool' { Stop-WebAppPool -Name 'DaveAI-DocsV2Pool'; 'StopPool: DaveAI-DocsV2Pool stopped' }
      'Revert' {
        Remove-Item 'C:\inetpub\sites\shop\debug.aspx' -ErrorAction SilentlyContinue
        $h = 'C:\inetpub\sites\api\v1\health.json'; (Get-Content $h -Raw).Replace('1.4.3-hotfix', '1.4.2') | Set-Content $h -NoNewline -Encoding UTF8
        $p = 'C:\inetpub\sites\shop\index.html'; (Get-Content $p -Raw).Replace('data-m="59" data-y="49">59<', 'data-m="49" data-y="39">49<') | Set-Content $p -NoNewline -Encoding UTF8
        if ((Get-WebAppPoolState -Name 'DaveAI-DocsV2Pool').Value -ne 'Started') { Start-WebAppPool -Name 'DaveAI-DocsV2Pool' }
        'Revert: removed debug.aspx, restored content, started DaveAI-DocsV2Pool'
      }
    }
  }
}
