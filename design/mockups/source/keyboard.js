// Layout proxy only. Actual keyboard, predictions and accessibility settings belong to iOS.
const keyIcon=(d,w=24)=>'<svg width="'+w+'" height="'+w+'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round">'+d+'</svg>'
const smile=keyIcon('<circle cx="12" cy="12" r="10"/><path d="M7 14q5 7 10 0M9 8v1m6-1v1"/>',27)
const shift=keyIcon('<path d="M2 12 12 2l10 10h-5v9H7v-9Z"/>')
const erase=keyIcon('<path d="M1 12 8 4h13q2 0 2 2v12q0 2-2 2H8Z M11 9l6 6m0-6-6 6"/>')
const enter=keyIcon('<path d="M21 5v10H3m5-5-5 5 5 5"/>')
const key=t=>'<span>'+t+'</span>'
const keys=(letters)=>letters.split('').map(key).join('')
const keyboard=(suggestions,upper=false)=>{
 const letters=t=>keys(upper?t.toUpperCase():t)
 return div('keyboard',div('predictions',suggestions.map(key).join(''))+
   div('keyrow',letters('qwertyuiop'))+div('keyrow',letters('asdfghjkl'))+
   div('keyrow',key(shift)+letters('zxcvbnm')+key(erase))+
   div('keyrow bottomKeys',key('123')+key('space')+key(enter))+div('kbBase',smile+icon('mic',26)))
}
const caret='<i class="caret"></i>'
const typed=(v='',context='',edit=false)=>'<footer>'+(edit?'':glass(icon('plus',23)))+
 glass(context+v+caret+(v?'':'Message'),'field '+(v?'draft ':'')+(context?'contextField':''))+
 (edit?glass(icon('tick',22),'compose'):v?send:glass(icon('mic',22),'mic'))+'</footer>'
const topLake=div('media',scene)
const walking=[topLake,msg('Found this lake near the trail.'),out('Wow. Can we get there by train?'),msg('Yes, there’s one at eight.'),msg('See you at the station?')]
const longer='I’ll get the tickets for both<br>of us on the way there.<br>Can you bring the map?<br>We can have breakfast<br>by the lake before we<br>start up the trail.'
const words=['at','tomorrow','then']
const writingStates={
  empty:[typed(),['I','The','Yes'],walking],
  text:[typed('I’ll bring the coffee'),words,walking],
  six:[typed(longer),['trail','trails','trailhead'],walking],
  reply:[typed('I’ll bring the coffee',fieldContext('Maya Bell','See you at the station?')),words,walking],
  edit:[typed('Can we take the train?',fieldContext('Editing message','Wow. Can we get there by train?'),true),['I','That','It'],walking.slice(0,3)],
  mention:[section(candidates)+typed('Thanks @'),['“@”','Nina','June'],[date,food,festival],msHead],
  ax:[typed('I’ll bring coffee'),words,walking.slice(1)],
  opaque:[typed('I’ll bring the coffee',fieldContext('Maya Bell','See you at the station?')),words,walking],
  recording:['<footer>'+glass(icon('trash'))+glass(recording.match(/<div class="wave">.*?<\/div>/)[0]+'0:08','field')+glass('<i></i>','stop')+'</footer>',null,[date,msg('Which trail should we take?'),...walking]],
  scroll:[glass(icon('down',19),'jump')+typed('Found it!'),['I','The','Yes'],[msg('Here’s the trail map.'),out('Thanks!'),topLake,msg('See you at the station?'),msg('I’ll get tickets.'),div('media',photo(6,'lake'))]]
}
for(const [state,[dock,prediction,items,head=chatHead]] of Object.entries(writingStates)){
 const html=head+div('kbDock',div('kbHistory',items.join(''))+dock)+(prediction?keyboard(prediction,state==='empty'):'')
 for(const theme of ['light','dark'])board('keyboard-'+state+(theme==='dark'?'-dark':''),html,'chat kb kb-'+state+' '+theme)
}
