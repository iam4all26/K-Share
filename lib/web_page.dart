const webPage = r'''<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>K-Share</title><style>
:root{--p:#7351ff;--g:#f6c101;--bg:#f6f4ff;--c:#fff;--t:#17122e;color-scheme:light dark}
@media(prefers-color-scheme:dark){:root{--bg:#0b0b14;--c:#17122e;--t:#f1effc}}
body{margin:0;font-family:Segoe UI,system-ui,sans-serif;background:var(--bg);color:var(--t)}
header{background:linear-gradient(120deg,#3b14b8,#7351ff,#9b51ff);color:#fff;padding:26px;border-radius:0 0 28px 28px}
h1{margin:0}main{max-width:720px;margin:20px auto;padding:0 16px}
section{background:var(--c);border-radius:20px;padding:20px;margin-bottom:16px;box-shadow:0 6px 24px #7351ff22}
button,.b{background:var(--p);color:#fff;border:0;border-radius:30px;padding:11px 22px;font-size:15px;cursor:pointer;text-decoration:none;display:inline-block}
input[type=text]{font-size:22px;padding:10px 16px;border-radius:30px;border:2px solid var(--p);width:9em;background:transparent;color:inherit}
#drop{border:2px dashed var(--p);border-radius:18px;padding:34px;text-align:center}
#drop.on{background:#7351ff22}.row{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:9px 0}
.row span{overflow-wrap:anywhere}progress{width:100%;height:12px;accent-color:var(--g)}[hidden]{display:none}
</style></head><body><header><h1>K-Share</h1><div>Share More. Faster. Anywhere.</div></header><main>
<section id="login"><p>Enter the code shown on the phone.</p><input id="code" type="text" inputmode="numeric" maxlength="6">
<button id="go">Connect</button><p id="msg"></p></section>
<div id="app" hidden>
<section><h2>Send to phone</h2><div id="drop">Drop files here, or<br><br><button id="pick">Choose files</button>
<input id="file" type="file" multiple hidden></div><p id="status"></p><progress id="bar" max="1" value="0" hidden></progress></section>
<section><h2>From the phone</h2><button id="refresh">Refresh</button> <button id="all">Download all</button><div id="list"></div></section>
</div></main><script>
const $=id=>document.getElementById(id);let code='',queue=[],busy=false;
const size=b=>b>1e9?(b/1073741824).toFixed(2)+' GB':b>1e6?(b/1048576).toFixed(1)+' MB':Math.ceil(b/1024)+' KB';
const url=(p,q='')=>p+'?code='+encodeURIComponent(code)+q;
async function load(){const r=await fetch(url('/list'));if(!r.ok)throw 0;const files=await r.json();
$('list').textContent=files.length?'':'Nothing selected on the phone yet.';
files.forEach((f,i)=>{const row=document.createElement('div');row.className='row';
const n=document.createElement('span');n.textContent=f.name+' ('+size(f.size)+')';
const a=document.createElement('a');a.className='b';a.textContent='Download';a.href=url('/get','&i='+i);a.download=f.name;
row.append(n,a);$('list').append(row)})}
$('go').onclick=async()=>{code=$('code').value.trim();try{await load();$('login').hidden=true;$('app').hidden=false}
catch(e){$('msg').textContent='Wrong code, or the phone screen is closed.'}};
$('code').onkeydown=e=>{if(e.key==='Enter')$('go').click()};
$('refresh').onclick=()=>load().catch(()=>$('status').textContent='Cannot reach the phone.');
$('all').onclick=()=>document.querySelectorAll('#list a').forEach((a,i)=>setTimeout(()=>a.click(),i*700));
function put(f){return new Promise((ok,no)=>{const x=new XMLHttpRequest(),t=Date.now();
x.open('POST',url('/up','&name='+encodeURIComponent(f.name)));
x.upload.onprogress=e=>{$('bar').value=e.loaded/e.total;
$('status').textContent=f.name+': '+size(e.loaded)+' of '+size(e.total)+' at '+(e.loaded/1048576/((Date.now()-t)/1000+.001)).toFixed(1)+' MB/s'};
x.onload=()=>x.status===200?ok():no();x.onerror=no;x.send(f)})}
async function send(files){queue.push(...files);if(busy)return;busy=true;$('bar').hidden=false;let n=0;
try{while(queue.length){await put(queue.shift());n++}$('status').textContent=n+' file(s) sent to the phone.'}
catch(e){queue=[];$('status').textContent='Upload failed. Check the phone and try again.'}
fetch(url('/done')).catch(()=>{});$('bar').hidden=true;busy=false}
$('pick').onclick=()=>$('file').click();$('file').onchange=e=>{send([...e.target.files]);e.target.value=''};
const d=$('drop');d.ondragover=e=>{e.preventDefault();d.classList.add('on')};d.ondragleave=()=>d.classList.remove('on');
d.ondrop=e=>{e.preventDefault();d.classList.remove('on');send([...e.dataTransfer.files])};
</script></body></html>''';
