<#
  Start-WebFarmConsole.ps1 - local web console for the web farm:
    http://localhost:<Port>/         Web Farm health report. Fix / Fix all raise a change request; nothing is changed directly.
    http://localhost:<Port>/change   Change Control site: approvals, scheduling, implementation, review and closure,
                                     plus detected changes that no approved change covers.
  Sign-in is Windows integrated (Negotiate/NTLM), so every request, approval and implementation is recorded against
  the real AD account of the person in the browser. Approvers must be in ChangeControl.ApproverGroups and, with
  RequireDifferentApprover on, cannot approve their own change. The same rules are enforced again in
  ChangeControl.psm1 and Invoke-WebFarmTracker.ps1, so they hold even if this console is bypassed.
  Listens on localhost only; every API call needs the per-page token, so other web sites cannot drive it.
  Usage:  .\Start-WebFarmConsole.ps1 [-Port 8088] [-NoBrowser]       (Ctrl+C to stop)
#>
param([int]$Port = 8088, [switch]$NoBrowser)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'ChangeControl.psm1') -Force
$Tracker = Join-Path $PSScriptRoot 'Invoke-WebFarmTracker.ps1'
$Report = Join-Path $PSScriptRoot 'Reports\webfarm.html'
$ChangePage = Join-Path $PSScriptRoot 'Templates\change.html'
$DataDir = Join-Path $PSScriptRoot 'Data'
$Token = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(24))
$Base = "http://localhost:$Port/"
$utf8 = [Text.UTF8Encoding]::new($false)
$Jobs = @{}   # change number -> running thread job

# ---------------------------------------------------------------- page shim for the health report
$shim = @"
<script>
(()=>{const TOKEN='$Token';
const post=async(p,b)=>{const r=await fetch(p,{method:'POST',headers:{'Content-Type':'application/json','X-WF-Token':TOKEN},body:JSON.stringify(b||{})});const j=await r.json();if(!r.ok||j.ok===false)throw new Error(j.error||('HTTP '+r.status));return j};
const e=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const modal=html=>{let m=document.getElementById('wfModal');if(!m){m=document.createElement('div');m.id='wfModal';m.style.cssText='position:fixed;inset:0;background:#0008;z-index:9999;display:flex;align-items:center;justify-content:center';document.body.appendChild(m)}
  m.innerHTML='<div style="background:var(--surface-1,#fff);color:var(--text-primary,#111);max-width:880px;width:94vw;max-height:88vh;overflow:auto;border-radius:10px;padding:20px 22px;box-shadow:0 20px 60px #0006">'+html+'</div>';m.style.display='flex';return m};
const close=()=>{const m=document.getElementById('wfModal');if(m)m.style.display='none'};
const pad=n=>String(n).padStart(2,'0'),loc=d=>d.getFullYear()+'-'+pad(d.getMonth()+1)+'-'+pad(d.getDate())+'T'+pad(d.getHours())+':'+pad(d.getMinutes());
const inp='style="width:100%;border:1px solid var(--border);background:var(--surface-1);color:var(--text-primary);padding:6px 8px;border-radius:6px;font:inherit"';
const raise=list=>new Promise(res=>{
  const high=list.some(f=>f.sev==='High'),s=new Date(),en=new Date(Date.now()+2*3600e3);
  const title=list.length===1?('Remediate '+list[0].rule+' '+list[0].title+' on '+(list[0].target||list[0].server)):('Remediate '+list.length+' compliance findings on the web farm');
  const m=modal('<h3 style="margin:0 0 4px">Raise change request</h3><p class="muted" style="margin:0 0 12px">Change control is mandatory: these fixes run only after a CAB approver approves the change, and only inside its window.</p>'+
   '<table style="margin-bottom:12px"><tr><th>Rule</th><th>Check</th><th>Server / target</th><th>Current</th></tr>'+list.map(f=>'<tr><td><b>'+e(f.rule)+'</b></td><td>'+e(f.title)+'</td><td>'+e(f.server)+' / '+e(f.target||'(server)')+'</td><td class="small">'+e(f.detail)+'</td></tr>').join('')+'</table>'+
   '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px">'+
   '<label style="grid-column:1/3">Short description<input id="crS" '+inp+' value="'+e(title)+'"></label>'+
   '<label>Type<select id="crT" '+inp+'><option>Normal</option><option>Emergency</option></select></label>'+
   '<label>Risk<select id="crR" '+inp+'><option'+(high?'':' selected')+'>Moderate</option><option'+(high?' selected':'')+'>High</option><option>Low</option></select></label>'+
   '<label>Planned start<input id="crB" type="datetime-local" '+inp+' value="'+loc(s)+'"></label><label>Planned end<input id="crE" type="datetime-local" '+inp+' value="'+loc(en)+'"></label>'+
   '<label style="grid-column:1/3">Business justification (required)<textarea id="crJ" rows="2" '+inp+' placeholder="Why this change is needed"></textarea></label>'+
   '<label style="grid-column:1/3">Backout plan<textarea id="crK" rows="2" '+inp+'>Each fix records its previous value on the change. To back out, re-apply the recorded previous value under a new change, then re-run the tracker to confirm.</textarea></label></div>'+
   '<p id="crErr" style="color:var(--critical)"></p><div style="display:flex;gap:10px;justify-content:flex-end"><button class="btn" id="crNo">Cancel</button><button class="btn pri" id="crGo">Submit for approval</button></div>');
  m.querySelector('#crNo').onclick=()=>{close();res({cancelled:true})};
  m.querySelector('#crGo').onclick=async()=>{const v=id=>m.querySelector(id).value;if(!v('#crJ').trim()){m.querySelector('#crErr').textContent='Business justification is required.';return}
    try{const r=await post('/api/cr',{short_description:v('#crS'),type:v('#crT'),risk:v('#crR'),start_date:new Date(v('#crB')).toISOString(),end_date:new Date(v('#crE')).toISOString(),justification:v('#crJ'),backout_plan:v('#crK'),source:'HealthCheck',
      description:'Compliance remediation raised from the Web Farm health report.',implementation_plan:'Invoke-WebFarmTracker.ps1 -Fix -ChangeId <this change>: applies only the listed items, re-collects, verifies each one and records before/after on this change.',test_plan:'The tracker re-runs every check after the fix; each item must show Verified.',
      items:list.map(f=>({rule:f.rule,server:f.server,target:f.target||'',title:f.title,before:f.detail,sev:f.sev}))});
      const n=r.change.number;modal('<h3 style="margin:0 0 6px">'+e(n)+' submitted for approval</h3><p>Nothing has been changed yet. A member of the CAB must approve it on the Change Control site; it can then be implemented inside its window.</p><div style="display:flex;gap:10px;justify-content:flex-end"><button class="btn" id="crX">Close</button><a class="btn pri" style="text-decoration:none" href="/change#'+e(n)+'">Open '+e(n)+'</a></div>').querySelector('#crX').onclick=close;res({ok:false,raised:n})}
    catch(x){m.querySelector('#crErr').textContent=x.message}}});
const byKey=f=>{const L=window.__wfFindings||[];const x=L.find(y=>y.Rule===f.rule&&y.Server===f.server&&(y.Target===f.target||(!f.target&&y.Scope==='Server')));return Object.assign({sev:x&&x.Sev,detail:x&&x.Detail},f)};
window.wfApp={fix:f=>raise([byKey(f)]),fixMany:l=>raise(l.map(byKey)),collect:async()=>{await post('/api/collect');setTimeout(()=>location.reload(),45000)}};
addEventListener('DOMContentLoaded',()=>{const h=document.querySelector('header .spacer');if(h)h.insertAdjacentHTML('afterend','<a class="btn pri" style="text-decoration:none" href="/change">Change Control ↗</a>')});
})();
</script>
"@

# ---------------------------------------------------------------- helpers
function Send($ctx, [int]$code, [string]$type, [string]$body) {
  $b = $utf8.GetBytes($body); $ctx.Response.StatusCode = $code; $ctx.Response.ContentType = "$type; charset=utf-8"
  $ctx.Response.Headers['Cache-Control'] = 'no-store'; $ctx.Response.Headers['X-Content-Type-Options'] = 'nosniff'; $ctx.Response.Headers['X-Frame-Options'] = 'DENY'
  $ctx.Response.OutputStream.Write($b, 0, $b.Length); $ctx.Response.Close()
}
function SendJson($ctx, $obj, [int]$code = 200) { Send $ctx $code 'application/json' (ConvertTo-Json -InputObject $obj -Depth 12 -Compress) }
function Get-Me($ctx) {
  $cfg = Get-CcConfig; $u = $ctx.User
  $isApp = $false; foreach ($g in @($cfg.ApproverGroups)) { try { if ($u.IsInRole($g)) { $isApp = $true } } catch {} }
  [ordered]@{ name = $u.Identity.Name; approver = $isApp; approverGroups = @($cfg.ApproverGroups); sod = [bool]$cfg.RequireDifferentApprover; approvalsRequired = [int]$cfg.ApprovalsRequired; enforce = [bool]$cfg.Enforce; serviceNow = $cfg.ServiceNow }
}
function Read-Detections([int]$days = 30) {
  $out = [Collections.Generic.List[object]]::new(); $since = (Get-Date).ToUniversalTime().AddDays(-$days).ToString('yyyy-MM-dd')
  foreach ($f in Get-ChildItem (Join-Path $DataDir 'changes') -Filter '*.jsonl' -ErrorAction SilentlyContinue | Where-Object BaseName -ge $since) {
    foreach ($l in [IO.File]::ReadAllLines($f.FullName)) { if ($l.Trim()) { try { $c = $l | ConvertFrom-Json -AsHashtable -DateKind String
          $out.Add([ordered]@{ Id = $c.Id; T = $c.T; When = $c.When; Server = $c.Server; Kind = $c.Kind; Object = $c.Object; Item = $c.Item; Action = $c.Action; Sev = $c.Sev
              Before = "$($c.Before)".Substring(0, [Math]::Min(300, "$($c.Before)".Length)); After = "$($c.After)".Substring(0, [Math]::Min(300, "$($c.After)".Length))
              Who = $c.Who; WhoSrc = $c.WhoSrc; Release = $c.Release; Planned = [bool]$c.Planned; ChangeId = $(if ("$($c.Release)" -match '(CHG\d{7})') { $matches[1] }) }) } catch {} } }
  }
  @($out | Sort-Object { $_.T } -Descending)
}
function Assert-CanWork($me, $c) {
  if ($me.name -ne $c.requested_by -and $me.name -ne $c.assigned_to -and -not $me.approver) { throw "Only the requester, the assignee or a CAB approver can work on $($c.number)." }
}
function Start-Work($number, [string[]]$argv, [string]$label, [string]$by) {
  if ($Jobs[$number] -and $Jobs[$number].State -eq 'Running') { throw "$number already has work running." }
  $Jobs[$number] = Start-ThreadJob -Name "$number $label" -ArgumentList $Tracker, $argv, $number, $by, $PSScriptRoot -ScriptBlock {
    param($tracker, $argv, $number, $by, $root)
    $p = @{}; for ($i = 0; $i -lt $argv.Count; $i += 2) { $p[$argv[$i]] = $argv[$i + 1] }
    try { & $tracker @p *>&1 | Out-String }
    catch {
      Import-Module (Join-Path $root 'ChangeControl.psm1') -Force
      try { $null = Add-CcNote $number 'system' "Implementation stopped: $($_.Exception.Message)" } catch {}
      "ERROR: $($_.Exception.Message)"
    }
  }
  Write-Host "$(Get-Date -f HH:mm:ss) $by started $label on $number"
}

# ---------------------------------------------------------------- server
$listener = [Net.HttpListener]::new(); $listener.Prefixes.Add($Base)
$listener.AuthenticationSchemes = [Net.AuthenticationSchemes]::Negotiate -bor [Net.AuthenticationSchemes]::Ntlm
$listener.Start()
Write-Host "Web Farm console:  report $Base   change control ${Base}change   (Windows sign-in, Ctrl+C to stop)"
if (-not $NoBrowser) { Start-Process "${Base}change" }
try {
  while ($listener.IsListening) {
    $task = $listener.GetContextAsync()
    while (-not $task.AsyncWaitHandle.WaitOne(500)) {
      foreach ($k in @($Jobs.Keys)) { $j = $Jobs[$k]; if ($j.State -ne 'Running') { $o = Receive-Job $j -ErrorAction SilentlyContinue | Out-String; Write-Host "$(Get-Date -f HH:mm:ss) $($j.Name) finished: $(($o -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 1))"; Remove-Job $j -Force; $Jobs.Remove($k) } }
    }
    $ctx = $task.GetAwaiter().GetResult(); $req = $ctx.Request; $path = $req.Url.AbsolutePath
    try {
      if (-not $ctx.User -or -not $ctx.User.Identity.IsAuthenticated) { Send $ctx 401 'text/plain' 'Windows sign-in required'; continue }
      $me = Get-Me $ctx
      if ($req.HttpMethod -eq 'GET' -and $path -eq '/') {
        $html = [IO.File]::ReadAllText($Report); $i = $html.IndexOf('<script>')
        $html = $html.Substring(0, $i) + $shim + $html.Substring($i)
        $html = $html.Replace('const findings=L.Findings||[];', 'const findings=L.Findings||[];window.__wfFindings=findings;')
        # under change control the buttons raise a change request instead of fixing
        $html = $html.Replace("`${APP?'Fix':'Copy fix'}", "`${APP?'Request fix':'Copy fix'}").Replace("Fix all auto-fixable", "Request fix for all")
        $html = $html.Replace("btn.textContent=r&&r.ok?'Done':r&&r.cancelled?'Fix':'Failed'", "btn.textContent=r&&r.raised?r.raised:r&&r.cancelled?'Request fix':'Failed'").Replace("if(r&&r.cancelled)btn.disabled=false", "if(r&&(r.cancelled||r.raised))btn.disabled=!!(r&&r.raised)")
        Send $ctx 200 'text/html' $html; continue
      }
      if ($req.HttpMethod -eq 'GET' -and $path -eq '/change') {
        $tpl = [IO.File]::ReadAllText($ChangePage); $r = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Templates\webfarm.html'))
        $css = [regex]::Match($r, '(?s)<style>(.*?)</style>').Groups[1].Value
        Send $ctx 200 'text/html' ($tpl.Replace('/*__CSS__*/', $css).Replace('__TOKEN__', $Token)); continue
      }
      if ($path -notlike '/api/*') { Send $ctx 404 'text/plain' 'Not found'; continue }
      $origin = $req.Headers['Origin']
      if ($req.Headers['X-WF-Token'] -ne $Token -or ($origin -and $origin.TrimEnd('/') -ne $Base.TrimEnd('/'))) { SendJson $ctx @{ ok = $false; error = 'Forbidden' } 403; continue }
      $body = if ($req.HasEntityBody) { [IO.StreamReader]::new($req.InputStream, $req.ContentEncoding).ReadToEnd() | ConvertFrom-Json -AsHashtable -DateKind String } else { @{} }
      if (-not $body) { $body = @{} }

      if ($req.HttpMethod -eq 'GET' -and $path -eq '/api/state') {
        $latest = try { Get-Content (Join-Path $DataDir 'latest.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String } catch { @{} }
        SendJson $ctx ([ordered]@{ ok = $true; me = $me; now = (Get-Date).ToUniversalTime().ToString('o'); running = @($Jobs.Keys)
            changes = @(Get-CcChange); detections = @(Read-Detections 30)
            sites = @($latest.Nodes | ForEach-Object { $_.Sites } | ForEach-Object { $_.Name } | Select-Object -Unique); servers = @($latest.Servers) })
        continue
      }
      if ($req.HttpMethod -ne 'POST') { SendJson $ctx @{ ok = $false; error = 'Method not allowed' } 405; continue }

      if ($path -eq '/api/collect') { Start-Work '_collect' @() 'collection' $me.name; SendJson $ctx @{ ok = $true }; continue }
      if ($path -eq '/api/cr') {
        $items = @($body.items | Where-Object { $_.rule -match '^WF-[A-Z]{3}-\d{2}$' } | ForEach-Object { [ordered]@{ rule = $_.rule; server = $_.server; target = "$($_.target)"; title = $_.title; before = $_.before; sev = $_.sev } })
        $src = if ($body.source -in 'HealthCheck', 'Release', 'Manual', 'Retrospective') { $body.source } else { 'Manual' }
        if (-not "$($body.justification)".Trim() -and $src -ne 'Retrospective') { throw 'Business justification is required.' }
        if ($src -eq 'Retrospective' -and -not @($body.linked).Count) { throw 'Select the detected changes this retrospective change records.' }
        $a = @{ ShortDescription = "$($body.short_description)"; Description = "$($body.description)"; Type = $(if ($body.type -eq 'Emergency') { 'Emergency' } else { 'Normal' })
          Risk = $(if ($body.risk -in 'High', 'Moderate', 'Low') { $body.risk } else { 'Moderate' }); Impact = $(if ($body.impact -in 'High', 'Medium', 'Low') { $body.impact } else { 'Medium' })
          Source = $src; Items = $items; LinkedDetections = @($body.linked); StartDate = $body.start_date; EndDate = $body.end_date; ConfigurationItem = "$($body.cmdb_ci)"
          ImplementationPlan = "$($body.implementation_plan)"; BackoutPlan = "$($body.backout_plan)"; TestPlan = "$($body.test_plan)"; Justification = "$($body.justification)"; RequestedBy = $me.name }
        if (-not $a.ShortDescription.Trim()) { throw 'Short description is required.' }
        $c = New-CcChange @a
        Write-Host "$(Get-Date -f HH:mm:ss) $($me.name) raised $($c.number): $($c.short_description)"
        SendJson $ctx @{ ok = $true; change = $c }; continue
      }
      if ($path -match '^/api/cr/(CHG\d{7})/(approve|reject|implement|complete|close|cancel|note)$') {
        $num = $matches[1]; $act = $matches[2]; $c = Get-CcChange $num
        switch ($act) {
          'approve' { $c = Approve-CcChange -Number $num -Approver $me.name -ApproverIsInGroup $me.approver -Comment "$($body.comment)" }
          'reject' { $c = Approve-CcChange -Number $num -Approver $me.name -ApproverIsInGroup $me.approver -Comment "$($body.comment)" -Reject }
          'implement' {
            Assert-CanWork $me $c
            $t = Test-CcCanImplement $num; if (-not $t.Ok) { throw $t.Reason }
            if (@($c.u_items).Count) { Start-Work $num @('Fix', $true, 'ChangeId', $num, 'Actor', $me.name, 'Confirm', $false) 'fixes' $me.name }
            else {
              $mins = [int][Math]::Max(5, ([datetimeoffset]::Parse($c.end_date).UtcDateTime - (Get-Date).ToUniversalTime()).TotalMinutes)
              Start-Work $num @('BeginRelease', $c.short_description, 'ChangeId', $num, 'Actor', $me.name, 'ReleaseMinutes', $mins) 'release window' $me.name
            }
          }
          'complete' { Assert-CanWork $me $c; if ($c.state -ne 'Implement') { throw "$num is not being implemented." }; Start-Work $num @('EndRelease', $true, 'Actor', $me.name) 'end release window' $me.name }
          'close' { Assert-CanWork $me $c; $c = Set-CcState -Number $num -State Closed -By $me.name -CloseCode "$($body.code)" -Note "$($body.notes)" }
          'cancel' { if ($me.name -ne $c.requested_by -and -not $me.approver) { throw 'Only the requester or a CAB approver can cancel a change.' }; $c = Set-CcState -Number $num -State Canceled -By $me.name -Note "$($body.note)" }
          'note' { $c = Add-CcNote $num $me.name "$($body.text)" }
        }
        Write-Host "$(Get-Date -f HH:mm:ss) $($me.name) $act $num"
        SendJson $ctx @{ ok = $true }; continue
      }
      SendJson $ctx @{ ok = $false; error = 'Unknown action' } 404
    } catch { Write-Warning "$path : $($_.Exception.Message)"; try { SendJson $ctx @{ ok = $false; error = $_.Exception.Message } 400 } catch {} }
  }
} finally { $listener.Stop(); $listener.Close(); Get-Job | Where-Object Name -like 'CHG*' | Remove-Job -Force -ErrorAction SilentlyContinue }
