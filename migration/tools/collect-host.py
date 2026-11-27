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
