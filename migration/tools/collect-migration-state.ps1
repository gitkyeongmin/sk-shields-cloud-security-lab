[CmdletBinding()]
param(
    [string]$Region = 'ap-northeast-2',
    [string]$Profile = 'default',
    [string]$WebName = 'diaglab-ec2-web-s1',
    [string]$WasName = 'diaglab-ec2-was-s1',
    [string]$OutDir = (Join-Path $PSScriptRoot 'migration-live')
)
$ErrorActionPreference = 'Stop'
$enc = New-Object System.Text.UTF8Encoding($false)
$aws = @('--region',$Region,'--profile',$Profile,'--no-cli-pager')
$null = Get-Command aws -ErrorAction Stop
$null = New-Item -ItemType Directory -Force -Path $OutDir
$batch = (New-Item -ItemType Directory -Path (Join-Path $OutDir ([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssffffZ')))).FullName

function Get-AwsJson([string[]]$ApiArgs) {
    $raw = & aws @aws @ApiArgs --output json
    if ($LASTEXITCODE -ne 0) { throw ('AWS CLI failed: ' + $ApiArgs[0] + ' ' + $ApiArgs[1]) }
    if ($raw) { ($raw -join "`n") | ConvertFrom-Json }
}
function Save-Json([string]$Name,$Value) {
    [IO.File]::WriteAllText((Join-Path $batch $Name),(ConvertTo-Json -Depth 20 -InputObject $Value),$enc)
}
# Sends only inventory queries. No package installation, configuration change or service restart.
$job = @'
import os, glob, json, hashlib, re, stat, subprocess, sys, zipfile
role=sys.argv[1]
def cli(*args):
    try:
        p=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=12)
        return p.stdout.decode("utf-8","replace").strip()[:2300]
    except (OSError,subprocess.TimeoutExpired) as exc:
        return type(exc).__name__
def info(p, digest=False):
    try:
        st=os.stat(p)
        v={"path":p,"realpath":os.path.realpath(p),"mode":oct(stat.S_IMODE(st.st_mode)),"uid":st.st_uid,"gid":st.st_gid}
        import pwd, grp
        try: v["owner"]=pwd.getpwuid(st.st_uid).pw_name
        except KeyError: pass
        try: v["group"]=grp.getgrgid(st.st_gid).gr_name
        except KeyError: pass
        try: v["selinux"]=os.getxattr(p,"security.selinux").decode("utf-8","replace").strip("\0")
        except (OSError,AttributeError): pass
        if stat.S_ISREG(st.st_mode):
            v["bytes"]=st.st_size
            if digest and st.st_size<160*1024*1024:
                h=hashlib.sha256()
                with open(p,"rb") as f:
                    for part in iter(lambda:f.read(65536),b""): h.update(part)
                v["sha256"]=h.hexdigest()
        return v
    except OSError as e: return {"path":p,"error":type(e).__name__}
svc="httpd" if role=="web" else "tomcat"
r={"role":role,"os":cli("cat","/etc/redhat-release"),"packages":cli("rpm","-q","httpd","tomcat","tomcat-servlet-4.0-api","java-17-openjdk","java-17-openjdk-devel","amazon-ssm-agent"),
   "service":cli("systemctl","show",svc,"-p","ActiveState","-p","UnitFileState","-p","FragmentPath","-p","DropInPaths","-p","User","-p","Group"),
   "selinux":cli("getenforce"),"listening":[l for l in cli("ss","-lnt").splitlines() if re.search(r":(80|8080|8081|8082)\s",l)]}
r["firewall"]=cli("firewall-cmd","--get-active-zones")
r["firewall_default_zone"]=cli("firewall-cmd","--get-default-zone")
r["firewall_default_ports"]=cli("firewall-cmd","--list-ports")
r["firewall_default_services"]=cli("firewall-cmd","--list-services")
if role=="web":
    files=["/var/www/html/upload.html","/var/www/html/documents.html","/var/www/html/a01-upload/upload.html","/var/www/html/a01-upload/documents.html","/usr/local/bin/web_login","/usr/local/bin/web_logout","/usr/bin/web_login","/usr/bin/web_logout","/etc/httpd/conf/httpd.conf"]
    files+=sorted(glob.glob("/etc/httpd/conf.d/*.conf"))
    r["files"]=[info(p,True) for p in files]
    route_directives={"listen","servername","documentroot","directoryindex","alias","proxypass","proxypassmatch","proxypassreverse","proxypassreversecookiepath","proxypreservehost","proxyrequests","proxytimeout","require","allowoverride","options","errorlog","customlog"}
    r["project_httpd"]={}
    for filename in ["reverse-proxy.conf","xml-secure-8081.conf","a01-demo-8082.conf"]:
        path="/etc/httpd/conf.d/"+filename
        try:
            kept=[]; omitted=0
            with open(path,encoding="utf-8",errors="replace") as conf:
                for line in conf:
                    line=line.strip()
                    if not line or line.startswith("#"): continue
                    directive=line.split(None,1)[0].lower()
                    section=bool(re.match(r"^</?(?:VirtualHost|Directory|LocationMatch|Location)(?:\s|>)",line,re.I))
                    has_secret=bool(re.search(r"(?i)(password|passwd|secret|token|authorization|bearer|https?://[^/ ]*@|\|)",line))
                    if (directive in route_directives or section) and not has_secret and len(line)<550:
                        kept.append(line)
                    else: omitted+=1
            r["project_httpd"][filename]={"routing_lines":kept,"other_directives_omitted":omitted}
        except OSError as e: r["project_httpd"][filename]={"error":type(e).__name__}
    r["vhosts"]=cli("httpd","-S")
    r["proxy_modules"]=[l for l in cli("httpd","-M").splitlines() if any(k in l for k in ["proxy","headers","authz_host"])]
    r["proxy_booleans"]=cli("getsebool","httpd_can_network_relay","httpd_can_network_connect")
else:
    base="/usr/share/tomcat/webapps"
    files=["/etc/tomcat/diaglab-db.properties","/var/lib/tomcat/diaglab/uploads","/var/lib/tomcat/diaglab/tmp","/opt/diaglab/src/lab","/opt/diaglab/build","/opt/diaglab/lib","/opt/diaglab/backup","/var/lib/tomcat/webapps","/usr/share/tomcat/webapps","/usr/share/tomcat/conf","/etc/tomcat/server.xml","/usr/share/java/tomcat-servlet-api.jar"]
    files+=glob.glob("/usr/share/tomcat/conf/Catalina/localhost/*.xml")
    files+=glob.glob("/opt/diaglab/src/lab/*.java")
    r["apps"]={}
    for app in ["app","a01-upload","a01-demo","healthcheck"]:
        war=base+"/"+app+".war"; appdir=base+"/"+app
        files.extend([war,appdir])
        pref="WEB-INF/classes/lab/"
        withzip=[]
        if os.path.isfile(war):
            try:
                with zipfile.ZipFile(war) as z:
                    withzip=sorted(n for n in z.namelist() if (n.startswith(pref) and n.endswith(".class")) or (n.startswith("WEB-INF/lib/") and n.endswith(".jar")))
            except (OSError,zipfile.BadZipFile): withzip=["unreadable WAR"]
        r["apps"][app]={"war_entries":withzip,"directory_classes":[os.path.basename(n) for n in sorted(glob.glob(appdir+"/"+pref+"*.class"))],"directory_jars":[os.path.basename(n) for n in sorted(glob.glob(appdir+"/WEB-INF/lib/*.jar"))]}
    r["files"]=[info(p,os.path.basename(p)!="diaglab-db.properties") for p in files]
    r["java"]=cli("java","-version")
    r["tomcat_identity"]=cli("id","tomcat")
    try:
        up="/var/lib/tomcat/diaglab/uploads"; docs=[e.stat(follow_symlinks=False) for e in os.scandir(up) if e.is_file(follow_symlinks=False)]
        r["uploads"]={"direct_file_count":len(docs),"direct_total_bytes":sum(x.st_size for x in docs)}
    except OSError as e: r["uploads"]={"error":type(e).__name__}
payload=json.dumps(r,ensure_ascii=True,separators=(",",":"))
if sys.argv[2:]==["--wire"]:
    import base64,gzip
    print(base64.b64encode(gzip.compress(payload.encode("ascii"))).decode("ascii"))
else:
    print(payload)
'@
$failed=@()
foreach ($role in @('web','was')) {
    try {
        $tag=if ($role -eq 'web') { $WebName } else { $WasName }
        $r=Get-AwsJson @('ec2','describe-instances','--filters',("Name=tag:Name,Values="+$tag),'Name=instance-state-name,Values=running')
        $found=@($r.Reservations | ForEach-Object { $_.Instances } | Where-Object { $_.InstanceId })
        if ($found.Count -ne 1) { throw ("Expected one running instance named "+$tag+"; found "+$found.Count) }
        $i=$found[0]
        $net=[ordered]@{name=$tag;instance=$i.InstanceId;subnet=$i.SubnetId;vpc=$i.VpcId;private_ip=$i.PrivateIpAddress;security_groups=$i.SecurityGroups;iam_profile=$i.IamInstanceProfile.Arn;az=$i.Placement.AvailabilityZone;volumes=$i.BlockDeviceMappings}
        Save-Json ("network-"+$role+".json") $net
        try {
            $sg=@($i.SecurityGroups | ForEach-Object { $_.GroupId })
            $sgResult=Get-AwsJson (@('ec2','describe-security-groups','--group-ids')+$sg)
            Save-Json ("sg-"+$role+".json") ($sgResult.SecurityGroups | Select-Object GroupId,VpcId,IpPermissions,IpPermissionsEgress)
            $sn=Get-AwsJson @('ec2','describe-subnets','--subnet-ids',$i.SubnetId)
            Save-Json ("subnet-"+$role+".json") ($sn.Subnets | Select-Object SubnetId,VpcId,CidrBlock,AvailabilityZone,MapPublicIpOnLaunch)
            $rt=Get-AwsJson @('ec2','describe-route-tables','--filters',("Name=association.subnet-id,Values="+$i.SubnetId))
            if (-not $rt.RouteTables) { $rt=Get-AwsJson @('ec2','describe-route-tables','--filters',("Name=vpc-id,Values="+$i.VpcId),'Name=association.main,Values=true') }
            Save-Json ("routes-"+$role+".json") ($rt.RouteTables | Select-Object RouteTableId,Routes)
            $ac=Get-AwsJson @('ec2','describe-network-acls','--filters',("Name=association.subnet-id,Values="+$i.SubnetId))
            Save-Json ("nacl-"+$role+".json") ($ac.NetworkAcls | Select-Object NetworkAclId,Entries)
        } catch { Write-Warning ($role+" network details incomplete: "+$_.Exception.Message) }
        $code=[Convert]::ToBase64String($enc.GetBytes($job))
        $cmd="printf '%s' '"+$code+"' | base64 -d | python3 - "+$role+" --wire"
        $params=Join-Path $batch ("params-"+$role+".json")
        [IO.File]::WriteAllText($params,(ConvertTo-Json -Compress @{commands=@($cmd)}),$enc)
        try {
            $res=Get-AwsJson @('ssm','send-command','--document-name','AWS-RunShellScript','--instance-ids',$i.InstanceId,'--comment','Read-only Web/WAS migration inventory','--parameters',("file://"+$params))
        } finally { Remove-Item -LiteralPath $params -ErrorAction SilentlyContinue }
        $id=$res.Command.CommandId
        $until=[DateTime]::UtcNow.AddMinutes(3)
        $inv=$null
        do {
            Start-Sleep -Seconds 3
            # Invocation IDs can take a few seconds to appear.
            $rr=& aws @aws ssm get-command-invocation --command-id $id --instance-id $i.InstanceId --output json 2>$null
            if ($LASTEXITCODE -eq 0) { $inv=($rr -join "`n")|ConvertFrom-Json }
        } while ((-not $inv -or $inv.Status -in @('Pending','InProgress','Delayed')) -and [DateTime]::UtcNow -lt $until)
        if (-not $inv -or $inv.Status -ne 'Success') { throw ("SSM inventory incomplete: "+$inv.Status) }
        if ($inv.StandardOutputContent.Length -ge 24000) { throw 'SSM output may be truncated; run collect-host.py on the instance.' }
        $compressed=[IO.MemoryStream]::new([Convert]::FromBase64String($inv.StandardOutputContent.Trim()))
        $gzip=[IO.Compression.GZipStream]::new($compressed,[IO.Compression.CompressionMode]::Decompress)
        $reader=[IO.StreamReader]::new($gzip)
        try { $meta=$reader.ReadToEnd() | ConvertFrom-Json }
        finally { $reader.Dispose(); $gzip.Dispose(); $compressed.Dispose() }
        Save-Json ("host-"+$role+".json") $meta
    } catch { $failed+=$role; Write-Warning ($role+": "+$_.Exception.Message) }
}
# If port forwarding is already running, also capture the public, signed-out HTML.
foreach ($entry in @(
    @('8081-upload.html','http://127.0.0.1:8081/upload.html','id="login-form"'),
    @('8081-documents.html','http://127.0.0.1:8081/documents.html','id="documents"'),
    @('8082-upload.html','http://127.0.0.1:8082/a01-upload/upload.html','id="login-form"'),
    @('8082-documents.html','http://127.0.0.1:8082/a01-upload/documents.html','id="documents"')
)) {
    $tmpPage=Join-Path $batch ($entry[0]+'.pending')
    try {
        & curl.exe --noproxy '*' -fsS --max-time 5 --max-filesize 1048576 --output $tmpPage $entry[1] 2>$null
        if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $tmpPage)) {
            $body=[IO.File]::ReadAllText($tmpPage)
            if ($body.Contains($entry[2]) -and $body -match '(?i)<!doctype html>') {
                Move-Item -LiteralPath $tmpPage -Destination (Join-Path $batch $entry[0])
            }
        }
    } catch { Write-Verbose ('No static page: '+$entry[0]) }
    finally { if (Test-Path -LiteralPath $tmpPage) { Remove-Item -LiteralPath $tmpPage } }
}
Write-Host ("Inventory folder: "+$batch)
if ($failed.Count) { exit 1 }

