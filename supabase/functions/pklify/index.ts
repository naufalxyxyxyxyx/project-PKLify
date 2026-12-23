import postgres from "npm:postgres@3.4.5";
import {createClient} from "npm:@supabase/supabase-js@2";
import {decodeBase64, encodeBase64} from "jsr:@std/encoding@1/base64";

type Row = Record<string, any>;
const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, {prepare:false, max:2, idle_timeout:15});
const url = Deno.env.get("SUPABASE_URL")!;
const options = {auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}};
const service = createClient(url,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,options);
const files = service.storage.from("pklify-private");
const cors = {"Access-Control-Allow-Origin":"*", "Access-Control-Allow-Headers":"authorization,apikey,content-type",
  "Access-Control-Allow-Methods":"POST, OPTIONS","Cache-Control":"no-store"};
const reply = (data:Row,status=200) => Response.json({success:status===200,...data},{status,headers:cors});
class Invalid extends Error {}
function check(ok:unknown,msg="Data tidak valid."): asserts ok { if(!ok) throw new Invalid(msg); }
function text(x:unknown,max=4000) {
  check(typeof x==="string" && x.trim().length && x.length<=max,"Lengkapi kolom wajib.");
  return x.trim();
}
function num(x:unknown) {
  check(typeof x==="number" || (typeof x==="string" && x.trim()!==""));
  check(Number.isFinite(Number(x)));
  return Number(x);
}
function date(x:string) {
  check(/^\d{4}-\d\d-\d\d$/.test(x) && Number.isFinite(Date.parse(x)) &&
    new Date(x).toISOString().slice(0,10)===x,"Tanggal tidak valid.");
  return x;
}
function schedule(d:Row) {
  const {work_days,start_time,end_time}=d;
  const time=/^([01]\d|2[0-3]):[0-5]\d$/;
  check(typeof work_days==="string" && /^[1-7](,[1-7])*$/.test(work_days) &&
    new Set(work_days.split(",")).size===work_days.split(",").length &&
    time.test(start_time) && time.test(end_time) && start_time<end_time,"Periksa hari dan jam kerja.");
  return {work_days,start_time,end_time};
}
function working(p:Row,day:string) {
  return day>=p.start_date && day<=p.end_date &&
    p.work_days.split(",").includes(String(new Date(day).getUTCDay()||7)) &&
    !p.holidays.split(/[,\s]+/).includes(day);
}
function summary(p:Row|null,acts:Row[],now:string) {
  const calendar:Row[]=[];
  const today=now.slice(0,10);
  if(p) for(let i=Date.parse(p.start_date); i<=Date.parse(p.end_date) && i<=Date.parse(today); i+=86400000){
    const tanggal=new Date(i).toISOString().slice(0,10);
    if(!working(p,tanggal)) continue;
    const relevant=acts.filter(a=>a.kind==="masuk" && a.tanggal===tanggal ||
      a.kind==="izin" && a.tanggal<=tanggal && a.end_date>=tanggal);
    const closed=tanggal<today || now.slice(11,16)>=p.end_time;
    const approved=relevant.find(a=>a.status==="disetujui");
    const status=approved ? (approved.kind==="masuk"?"hadir":"izin") :
      relevant.some(a=>a.status==="menunggu")?"menunggu verifikasi":closed?"alpa":"belum presensi";
    calendar.push({tanggal,status,closed});
  }
  const counted=calendar.filter(c=>c.closed && c.status!=="izin");
  const attendance_score=!counted.length || counted.some(c=>c.status==="menunggu verifikasi") ? null :
    +(100*counted.filter(c=>c.status==="hadir").length/counted.length).toFixed(2);
  return {calendar:calendar.reverse(),attendance_score};
}
const types:Record<string,[string,number[]]>={
  jpeg:["image/jpeg",[255,216,255]],jpg:["image/jpeg",[255,216,255]],
  png:["image/png",[137,80,78,71,13,10,26,10]],webp:["image/webp",[82,73,70,70]],
  pdf:["application/pdf",[37,80,68,70]],doc:["application/msword",[208,207,17,224]],
  docx:["application/vnd.openxmlformats-officedocument.wordprocessingml.document",[80,75,3,4]]
};
function upload(d:Row) {
  const name=text(d.filename,240);
  check(!/[\\/\x00-\x1f]/.test(name));
  const ext=name.split(".").pop()!.toLowerCase();
  check(Object.hasOwn(types,ext) && typeof d.upload==="string" && d.upload.length<=6990508);
  const [mime,magic]=types[ext], bytes=decodeBase64(d.upload);
  check(bytes.length<=5242880 && magic.every((v,i)=>bytes[i]===v) &&
    (ext!=="webp" || String.fromCharCode(...bytes.slice(8,12))==="WEBP"),"Lampiran tidak valid.");
  return {name,mime,bytes};
}
Deno.serve(async req=>{
  if(req.method==="OPTIONS") return new Response(null,{headers:cors});
  if(req.method!=="POST") return reply({message:"Gunakan POST."},405);
  const auth=createClient(url,Deno.env.get("SUPABASE_ANON_KEY")!,options).auth;
  const denied=()=>reply({message:"Identitas, peran, atau kata sandi salah."},401);
  try {
    const {action,data:d}=await req.json();
    check(d && typeof d==="object" && !Array.isArray(d));
    if(action==="login" || action==="refresh"){
      if(action==="refresh"){
        const {data:{session}}=await auth.refreshSession({refresh_token:text(d.refresh_token)});
        return session?reply({token:session.access_token,refresh_token:session.refresh_token}):denied();
      }
      const [account]=await sql`select a.id,a.identity,a.nama,a.role,u.email,a.uid from pklify.accounts a
        join auth.users u on u.id=a.uid where a.identity=${text(d.identity,100)} and a.role=${text(d.role,10)}`;
      if(!account || typeof d.password!=="string") return denied();
      const {data:{session}}=await auth.signInWithPassword({email:account.email,password:d.password});
      if(!session || session.user.id!==account.uid) return denied();
      const {id,identity,nama,role}=account;
      return reply({user:{id,identity,nama,role},token:session.access_token,refresh_token:session.refresh_token});
    }
    const token=req.headers.get("authorization")?.match(/^Bearer (.+)$/i)?.[1];
    if(!token) return denied();
    const {data:{user}}=await service.auth.getUser(token);
    if(!user) return denied();
    const [me]=await sql`select id,identity,nama,role from pklify.accounts where uid=${user.id}`;
    if(!me) return denied();
    const admin=me.role==="admin", teacher=me.role==="guru", student=me.role==="siswa";
    if(action==="logout"){
      await service.auth.admin.signOut(token,"local");
      return reply({});
    }
    if(action==="create_user"){
      check(admin && ["guru","siswa"].includes(d.role),"Akses ditolak.");
      const identity=text(d.identity,100), nama=text(d.nama,150);
      check(typeof d.password==="string" && d.password.length>=8,"Kata sandi minimal 8 karakter.");
      const created=await service.auth.admin.createUser({
        email:crypto.randomUUID()+"@accounts.pklify.invalid",password:d.password,email_confirm:true
      });
      if(!created.data.user) throw new Invalid("Akun gagal dibuat. Periksa kata sandi.");
      const uid=created.data.user.id;
      try {
        await sql.begin(async tx=>{
          const [a]=await tx`insert into pklify.accounts(uid,identity,nama,role)
            values(${uid},${identity},${nama},${d.role}) returning id`;
          if(d.role==="siswa") await tx`insert into pklify.students(id) values(${a.id})`;
          await tx`insert into pklify.events(actor,action,detail) values(${me.id},'akun_dibuat',${identity})`;
        });
      }catch(e){
        if(e instanceof postgres.PostgresError) await service.auth.admin.deleteUser(uid);
        throw e;
      }
      return reply({});
    }
    const now=new Date(Date.now()+7*3600000).toISOString().slice(0,19);
    const today=now.slice(0,10);
    const visible=admin?sql`true`:teacher?sql`s.teacher=${me.id}`:sql`s.id=${me.id}`;
    if(action==="attachment"){
      const [file]=await sql`select r.object_path from pklify.records r join pklify.students s on s.id=r.student
        where ${visible} and r.category='activities' and r.id=${num(d.id)}`;
      check(file?.object_path,"Lampiran tidak tersedia.");
      const {data}=await files.download(file.object_path);
      check(data,"Lampiran gagal dimuat.");
      return reply({bytes:encodeBase64(await data.arrayBuffer())});
    }
    if(action==="mark_notifications_read"){
      await sql`update pklify.accounts set last_read=greatest(last_read,${num(d.through)}) where id=${me.id}`;
      return reply({});
    }
    if(action==="overview"){
      return await sql.begin("isolation level repeatable read read only",async tx=>{
        const roster=await tx`select s.*,a.nama,a.identity,t.nama guru from pklify.students s
          join pklify.accounts a on a.id=s.id left join pklify.accounts t on t.id=s.teacher
          where ${visible} order by a.nama`;
        const records=await tx`select r.* from pklify.records r join pklify.students s on s.id=r.student
          where ${visible} order by r.id desc`;
        const events=await tx`select e.id,e.student siswa_id,a.nama,e.action,e.detail,
          to_char(e.created_at at time zone 'Asia/Jakarta','YYYY-MM-DD HH24:MI') created_at,
          b.nama student_name,e.id>m.last_read unread
          from pklify.events e join pklify.accounts a on a.id=e.actor
          join pklify.accounts m on m.id=${me.id}
          left join pklify.students s on s.id=e.student left join pklify.accounts b on b.id=e.student
          where ${visible} order by e.id desc`;
        const relevant=student?["location_review","pemeriksaan","nilai_diterbitkan","penempatan_diubah"]:
          teacher?["activity","location_request","location_set"]:["akun_dibuat","penempatan_diubah"];
        const notifications=events.filter(e=>relevant.includes(e.action)).slice(0,30);
        const students=roster.map(s=>{
          const list=(category:string)=>records.filter(r=>r.student===s.id && r.category===category)
            .map(r=>({...r.body,id:r.id,siswa_id:s.id}));
          const activities=list("activities");
          return {user:{id:s.id,nama:s.nama,identity:s.identity,role:"siswa"},
            placement:s.placement?{...s.placement,guru:s.guru}:null,
            locations:list("locations"),activities,...summary(s.placement,activities,now),
            grade:student && !s.grade?.published_at?null:s.grade,
            audit:events.filter(e=>e.siswa_id===s.id).slice(0,100)};
        });
        const teachers=admin?await tx`select id,identity,nama,role from pklify.accounts where role='guru' order by nama`:[];
        return reply({user:me,students,teachers,server_time:now,notifications,
          unread_notifications:notifications.filter(n=>n.unread).length});
      });
    }
    const roles:Record<string,string[]>={
      placement:["admin"],location_request:["siswa"],location_review:["guru"],location_set:["guru","admin"],
      activity:["siswa"],revise:["siswa"],review:["guru"],grade:["guru"]
    };
    check(Object.hasOwn(roles,action) && roles[action].includes(me.role),"Akses ditolak.");
    const category=action==="location_review"?"locations":"activities";
    const byRecord=["location_review","review","revise"].includes(action);
    const id=student?me.id:byRecord?
      (await sql`select student from pklify.records where id=${num(d.id)} and category=${category}`)[0]?.student:num(d.siswa_id);
    check(id,"Siswa tidak ditemukan.");
    const file=student && ["activity","revise"].includes(action) && d.upload?upload(d):null;
    const path=file?id+"/"+crypto.randomUUID():null;
    let obsolete:string|null=null;
    await sql.begin(async tx=>{
      const [s]=await tx`select * from pklify.students s where ${visible} and s.id=${id} for update`;
      check(s,"Siswa tidak ditemukan.");
      const p=s.placement;
      const records=await tx`select * from pklify.records where student=${id} order by id desc`;
      const acts:Row[]=records.filter(r=>r.category==="activities").map(r=>({...r.body,id:r.id}));
      const loc=records.filter(r=>r.category==="locations");
      const current=byRecord?records.find(r=>r.id===num(d.id) && r.category===category):null;
      if(byRecord) check(current,"Data tidak ditemukan.");
      const old=current?.body;
      const audit=(name:string,detail:string)=>tx`insert into pklify.events(student,actor,action,detail)
        values(${id},${me.id},${name},${detail})`;
      const draft=()=>tx`update pklify.students set grade=grade || '{"published_at":null}'::jsonb where id=${id}`;
      const supersede=()=>tx`update pklify.records set body=body || '{"status":"digantikan"}'::jsonb
        where student=${id} and category='locations' and body->>'status'='menunggu'`;
      if(action==="placement"){
        const guru=num(d.guru_id), start=date(d.start_date), end=date(d.end_date);
        check((await tx`select id from pklify.accounts where id=${guru} and role='guru'`).length,"Guru tidak valid.");
        check(end>=start && Date.parse(end)-Date.parse(start)<=732*86400000,"Periode tidak valid.");
        const holidays=String(d.holidays??"").split(/[,\s]+/).filter(Boolean).map(date);
        check(holidays.every(h=>h>=start && h<=end),"Libur di luar periode.");
        if(s.teacher!==guru) await supersede();
        const next={tempat:"Belum ditentukan",latitude:null,longitude:null,...p,
          guru_id:guru,siswa_id:id,radius:40,start_date:start,end_date:end,holidays:holidays.join(","),...schedule(d)};
        await tx`update pklify.students set teacher=${guru},placement=${tx.json(next)} where id=${id}`;
        await draft();
        await audit("penempatan_diubah",text(d.reason));
        return;
      }
      check(p,"Admin perlu mengatur penempatan terlebih dahulu.");
      if(action.startsWith("location_")){
        const version=loc.find(l=>l.body.status==="disetujui")?.id??0;
        check(num(old?.base_version??d.base_version)===version,"Lokasi telah berubah. Muat ulang.");
        let entry:Row;
        if(action==="location_review"){
          check(old.status==="menunggu" && ["disetujui","perlu_revisi","ditolak"].includes(d.status),"Keputusan tidak valid.");
          entry={...old,status:d.status,feedback:d.status==="disetujui"?"Disetujui guru pembimbing.":text(d.feedback),
            pemeriksa:me.nama,reviewed_at:now};
          if(d.status==="disetujui" && d.feedback?.trim()) entry.feedback=text(d.feedback);
          await tx`update pklify.records set body=${tx.json(entry)} where id=${current!.id}`;
        }else{
          if(student) check(!loc.some(l=>l.body.status==="menunggu"),"Masih ada pengajuan menunggu.");
          else await supersede();
          entry={tempat:text(d.tempat),alamat:text(d.alamat),reason:text(d.reason),
            kontak_nama:text(d.kontak_nama),kontak_telepon:text(d.kontak_telepon,20),
            latitude:num(d.latitude),longitude:num(d.longitude),...schedule(d),base_version:version,
            pengaju:me.nama,created_at:now,feedback:"",status:student?"menunggu":"disetujui"};
          check(Math.abs(entry.latitude)<=90 && Math.abs(entry.longitude)<=180 && /^[0-9+()\s-]{8,20}$/.test(entry.kontak_telepon));
          await tx`insert into pklify.records(student,category,body) values(${id},'locations',${tx.json(entry)})`;
        }
        if(entry.status==="disetujui"){
          const next={...p,...schedule(entry)};
          for(const k of ["tempat","alamat","kontak_nama","kontak_telepon","latitude","longitude"]) next[k]=entry[k];
          await tx`update pklify.students set placement=${tx.json(next)} where id=${id}`;
          await draft();
        }
        await audit(action,entry.tempat+" • "+entry.status);
        return;
      }
      if(action==="grade"){
        const j=num(d.journal_score), k=num(d.performance_score);
        check(j>=0&&j<=100&&k>=0&&k<=100,"Nilai harus 0–100.");
        const a=summary(p,acts,now).attendance_score;
        const publish=d.publish===true;
        if(publish) check(now>=p.end_date+"T"+p.end_time && a!==null &&
          !acts.some(r=>["menunggu","perlu_revisi"].includes(r.status)),"Tunggu PKL selesai dan periksa semua aktivitas.");
        const grade={siswa_id:id,journal_score:j,performance_score:k,attendance_score:a,
          final_score:a===null?null:+(a*.2+j*.3+k*.5).toFixed(2),note:String(d.note??""),
          published_at:publish?now:null,updated_at:now};
        await tx`update pklify.students set grade=${tx.json(grade)} where id=${id}`;
        await audit(publish?"nilai_diterbitkan":"draf_nilai_disimpan",publish?"Nilai tersedia":"Draf diperbarui");
        return;
      }
      const leave=(day:string)=>acts.some(a=>a.kind==="izin"&&a.status==="disetujui"&&a.tanggal<=day&&a.end_date>=day);
      if(action==="review"){
        check(old.kind!=="dokumentasi" && (old.kind==="jurnal"?["disetujui","perlu_revisi"]:["disetujui","ditolak"]).includes(d.status));
        if(d.status==="disetujui"){
          if(old.kind==="izin") check(!acts.some(a=>["masuk","pulang"].includes(a.kind)&&a.status==="disetujui"&&a.tanggal>=old.tanggal&&a.tanggal<=old.end_date),"Sudah ada presensi.");
          if(["masuk","pulang"].includes(old.kind)) check(!leave(old.tanggal),"Sudah ada izin.");
        }
        const updated={...old,status:d.status,feedback:text(d.feedback),updated_at:now};
        await tx`update pklify.records set body=${tx.json(updated)} where id=${current!.id}`;
        await draft();
        await audit("pemeriksaan",old.kind+" • "+d.status);
        return;
      }
      if(action==="revise") check(old.kind==="jurnal" && old.status==="perlu_revisi","Jurnal tidak bisa direvisi.");
      const kind=old?.kind??d.kind;
      check(["masuk","pulang","jurnal","izin","dokumentasi"].includes(kind));
      const attendance=["masuk","pulang"].includes(kind);
      const day=attendance?today:date(old?.tanggal??d.tanggal);
      check(day>=p.start_date && day<=p.end_date,"Di luar periode PKL.");
      const a:Row={kind,tanggal:day,end_date:null,title:text(d.title),body:String(d.body??"").trim(),
        learned:String(d.learned??""),obstacles:String(d.obstacles??""),status:kind==="dokumentasi"?"tersimpan":"menunggu",
        created_at:old?.created_at??now,updated_at:now,feedback:"",has_file:old?.has_file??false,
        mime:old?.mime??null,original_name:old?.original_name??null};
      if(kind!=="jurnal") check(file?.mime.startsWith("image/"),"Foto wajib dilampirkan.");
      if(attendance){
        check(working(p,day),"Hari ini bukan jadwal PKL.");
        check(!leave(day) && !acts.some(r=>r.kind===kind && r.tanggal===day),"Sudah ada izin atau presensi.");
        if(kind==="pulang") check(acts.some(r=>r.kind==="masuk"&&r.tanggal===day&&["disetujui","menunggu"].includes(r.status)),"Presensi masuk dahulu.");
        const lat=num(d.latitude),lng=num(d.longitude),acc=num(d.accuracy);
        check(Math.abs(lat)<=90 && Math.abs(lng)<=180 && acc>0 && String(d.mocked)==="false" &&
          Math.abs(Date.now()-Date.parse(d.captured_at))<=120000,"Lokasi tidak valid atau sudah kedaluwarsa.");
        const rad=Math.PI/180;
        const h=Math.sin((lat-p.latitude)*rad/2)**2+Math.cos(lat*rad)*Math.cos(p.latitude*rad)*Math.sin((lng-p.longitude)*rad/2)**2;
        const distance=p.latitude==null?null:12742000*Math.asin(Math.sqrt(Math.min(1,h)));
        const valid=distance!==null && distance<=40 && acc<=40;
        check(valid || (d.exception==="1" && a.body.length>=5),"Lokasi di luar jangkauan. Sertakan alasan kendala.");
        Object.assign(a,{latitude:lat,longitude:lng,accuracy:acc,distance,status:valid?"disetujui":"menunggu"});
      }else{
        check(a.body.length,"Isi keterangan kegiatan.");
        if(kind==="izin"){
          a.end_date=date(d.end_date);
          check(a.end_date>=day && a.end_date<=p.end_date &&
            !acts.some(r=>r.kind==="izin"&&["menunggu","disetujui"].includes(r.status)&&r.tanggal<=a.end_date&&r.end_date>=day),"Rentang izin tidak valid atau bertumpuk.");
        }else check(day<=today,"Tanggal belum terjadi.");
      }
      if(file && path){
        const {error}=await files.upload(path,file.bytes,{contentType:file.mime});
        check(!error,"Lampiran gagal diunggah.");
        Object.assign(a,{has_file:true,mime:file.mime,original_name:file.name});
        obsolete=current?.object_path??null;
      }
      if(current) await tx`update pklify.records set body=${tx.json(a)},object_path=${path??current.object_path} where id=${current.id}`;
      else await tx`insert into pklify.records(student,category,body,object_path)
        values(${id},'activities',${tx.json(a)},${path})`;
      if(kind!=="dokumentasi") await draft();
      await audit(action,kind+" • "+day);
    });
    if(obsolete) await files.remove([obsolete]).catch(()=>{});
    return reply({});
  }catch(e){
    if(e instanceof Invalid) return reply({message:e.message},400);
    if(e instanceof postgres.PostgresError && e.code==="23505") return reply({message:"Identitas sudah digunakan."},409);
    console.error(e instanceof postgres.PostgresError?e.code:"request_failed");
    return reply({message:"Permintaan gagal. Muat ulang untuk memeriksa data."},500);
  }
});
