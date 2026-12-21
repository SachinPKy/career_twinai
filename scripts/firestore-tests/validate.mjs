import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,getDoc,setDoc,updateDoc,serverTimestamp,runTransaction,writeBatch,arrayUnion} from 'firebase/firestore';
import {readFileSync} from 'node:fs';
const test=await initializeTestEnvironment({projectId:'demo-twin-'+Date.now(),firestore:{host:'127.0.0.1',port:8791,rules:readFileSync(new URL('../../firestore.rules',import.meta.url),'utf8')}});
try {
  const key='cert-'+Date.now();
  const room='classrooms/BCDE234567';
  await test.withSecurityRulesDisabled(async c=>{
    const db=c.firestore();
    for(const uid of ['a','b','m1','m2','staff'])await setDoc(doc(db,'students/'+uid),{uid});
    await setDoc(doc(db,room),{owner:'m1',second:'m2',members:['a']});
  });
  const account=(uid,claims={})=>test.authenticatedContext(uid,{email_verified:true,email:'student@example.org',...claims}).firestore();
  const a=account('a'), faculty=account('staff',{role:'faculty'}), anon=test.unauthenticatedContext().firestore();
  const m1=account('m1'),m2=account('m2'),outside=account('b',{role:'tnp'});
  for(const db of [a,m1,m2,faculty,anon,outside]){
    await assertFails(getDoc(doc(db,room)));
    await assertFails(updateDoc(doc(db,room),{second:'b'}));
  }
  await assertFails(updateDoc(doc(a,'students/a'),{email:'spoof@example.org'}));
  await assertFails(updateDoc(doc(a,'students/a'),{password:'not-stored'}));
  for (const path of ['students/a','users/a','students/a/activities/x','students/a/reminders/z','users/a/messages/m','drives/d']){
    await assertFails(getDoc(doc(anon,path)));await assertFails(setDoc(doc(anon,path),{}));await assertSucceeds(getDoc(doc(a,path)));
  }
  await assertFails(getDoc(doc(a,'students/b')));
  await assertFails(getDoc(doc(faculty,'students/a')));
  await assertFails(updateDoc(doc(a,'students/a'),{role:'faculty'}));
  await assertSucceeds(updateDoc(doc(a,'students/a'),{cgpa:8,skills:['SQL']}));
  await assertSucceeds(setDoc(doc(a,'students/a/practiceDays/2026-12-10'),{entries:{},updatedAt:serverTimestamp()}));
  await assertSucceeds(setDoc(doc(a,'students/a/reminders/z'),{title:'SQL',url:'https://example.org/',due:new Date()}));
  const event={title:'Project showcase',provider:'Club',place:'Thrissur',mode:'In person',date:'2027-05-12',kind:'Hackathon',skills:['SQL'],url:'',createdBy:'a',active:true};
  const suggestion=room+'/eventSuggestions/z',published=room+'/campusEvents/z',job=room+'/drives/job';
  for(const db of [anon,faculty,outside,account('a',{email_verified:false})]){
    for(const path of [suggestion,published,job]){
      await assertFails(getDoc(doc(db,path)));
      await assertFails(setDoc(doc(db,path),event));
    }
  }
  for(const db of [m1,m2]){
    await assertFails(getDoc(doc(db,'students/a')));
    await assertFails(getDoc(doc(db,'users/a/messages/x')));
    await assertFails(setDoc(doc(db,'users/a/messages/x'),{text:'no'}));
    await assertFails(getDoc(doc(db,'students/a/reminders/x')));
    await assertFails(setDoc(doc(db,'campusEvents/old'),event));
  }
  await assertSucceeds(setDoc(doc(a,suggestion),event));
  await assertFails(setDoc(doc(a,published),event));
  await assertFails(getDoc(doc(a,suggestion)));
  await assertSucceeds(getDoc(doc(m1,suggestion)));
  await assertSucceeds(runTransaction(m2,async tx=>{
    const ref=doc(m2,suggestion);
    const data=(await tx.get(ref)).data();
    tx.set(doc(m2,published),{...data,createdBy:'m2'});
    tx.delete(ref);
  }));
  await assertSucceeds(getDoc(doc(a,published)));
  await assertSucceeds(updateDoc(doc(m1,published),{active:false}));
  const drive={role:'Analyst',company:'Test',sourceUrl:'https://example.org/',minCgpa:null,minSemester:5,requiredSkills:['SQL'],eligibleDepartments:[],deadline:null,active:true,id:'job'};
  await assertFails(setDoc(doc(a,job),{...drive,createdBy:'a'}));
  await assertFails(setDoc(doc(outside,job),{...drive,createdBy:'b'}));
  await assertSucceeds(setDoc(doc(m1,job),{...drive,createdBy:'m1'}));
  await assertSucceeds(getDoc(doc(a,job)));
  await test.withSecurityRulesDisabled(async c=>updateDoc(doc(c.firestore(),room),{members:[],second:''}));
  await assertFails(getDoc(doc(a,job)));
  await assertFails(getDoc(doc(m2,published)));
  const profile = {uid:'a',id:'a',name:'Test Student',email:'student@example.org',cgpa:8.1,
    careerPath:'Data Analyst',target_role:'Data Analyst',skills:['SQL'],skill_levels:{SQL:60},
    currentSemesterNum:4,current_semester:4,profileComplete:true};
  const save=writeBatch(a);
  for (const path of ['students/a','users/a']) save.set(doc(a,path),profile,{merge:true});
  await assertSucceeds(save.commit());
  const activity=writeBatch(a);
  for (const path of ['students/a','users/a']) {
    activity.set(doc(a,path),{skills:arrayUnion('Python'),updatedAt:serverTimestamp()},{merge:true});
  }
  activity.set(doc(a,'students/a/activities/'+key),{id:key,title:'Python',duration:3,skillsEarned:['Python'],
    certificateScreened:true,certificateStatus:'SCREENED',certificateChecks:{qr_detected:true},certificateReasons:[]});
  await assertSucceeds(activity.commit());
  await assertFails(updateDoc(doc(a,'students/b'),{skills:['C++']}));
  console.log('Passed class isolation, revocation, jobs, profile, event, reminder and practice checks');
}finally{await test.cleanup()}
