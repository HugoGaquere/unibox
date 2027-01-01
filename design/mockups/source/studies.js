// Original drawings stand in for system symbols in these design studies.
const drawings = {
  back: '<path d="M15.5 4 7.5 12l8 8" stroke-width="2.6"/>',
  down: '<path d="m6 9 6 6 6-6" stroke-width="2.8"/>',
  search: '<circle cx="10.3" cy="10.3" r="7.5"/><path d="m16 16 5.3 5.3" stroke-width="2.4"/>',
  filter: '<path d="M2 5.5h20M6 12h12m-9 6.5h6" stroke-width="2.1"/>',
  write: '<path d="M12.5 4.7H6a3 3 0 0 0-3 3V18a3 3 0 0 0 3 3h10.5a3 3 0 0 0 3-3v-6.5"/><path fill="currentColor" stroke="none" d="m8 16 1.1-3.8 10-10a1.2 1.2 0 0 1 1.8 0l1 1a1.2 1.2 0 0 1 0 1.7L11.8 15Z"/><path stroke="var(--pen,#fff)" stroke-width="1" d="m17.5 3.2 3.3 3.3"/>',
  star: '<path d="M12 2.5 15 9l7 .6-5.3 4.9 1.6 7L12 18l-6.3 3.5 1.6-7L2 9.6 9 9Z" fill="currentColor"/>',
  mute: '<path d="m3 3 18 18M10 20q2 3 4 0M6 7q-1 1-1 6l-2 4h13M10 3c5-1 8 2 8 7l.5 3" stroke-width="2.2"/>',
  more: '<path d="M5 12h.1m6.8 0h.1m6.8 0h.1" stroke-width="3.6"/>',
  plus: '<path d="M4 12h16M12 4v16" stroke-width="2.3"/>',
  mic: '<rect x="8.5" y="2" width="7" height="13" rx="3.5"/><path d="M5 11.5a7 7 0 0 0 14 0M12 19v3"/>',
  photo: '<rect x="2" y="4.3" width="20" height="15.4" rx="3"/><circle cx="8" cy="9.5" r="1.25" fill="currentColor"/><path d="m3 18 5-4 3 2 5-6 6 5"/>',
  play:'<path fill="currentColor" d="M6 4Q6 2 8 3l13 8q1.5 1 0 2L8 21Q6 22 6 20Z"/>',
  wave:'<path d="M2 10v4m4-8v12m4-15v18m4-14v10m4-12v14m4-9v4" stroke-width="2.35"/>',
  heart:'<path stroke="none" fill="currentColor" d="M12 21C9 19 1 14 1 8a6 6 0 0 1 11-3A6 6 0 0 1 23 8c0 6-8 11-11 13Z"/>',
  send:'<path d="M12 20V4m-7 7 7-7 7 7" stroke-width="2.8"/>'
}
const icon = (id,size=22)=>`<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">${drawings[id]}</svg>`
const photo = (n,cls='')=>`<span class="picture ${cls}" style="--x:${n%3*50}%;--y:${Math.floor(n/3)*50}%"></span>`
const statusBar = `<div class="status"><b>9:41</b><i></i>
<svg width="79" height="16" viewBox="0 0 79 16" fill="currentColor">
<rect x="1" y="9" width="3.6" height="5" rx="1"/><rect x="6" y="7" width="3.6" height="7" rx="1"/><rect x="11" y="4" width="3.6" height="10" rx="1"/><rect x="16" y="1" width="3.6" height="13" rx="1"/>
<path d="M25 5Q34 -3 43 5l-2.2 2.3q-6.8-6-13.6 0ZM28.4 8.6q5.6-5.1 11.2 0l-2.2 2.3q-3.4-3-6.8 0ZM31.7 12.1q2.3-2.1 4.6 0L34 14.6Z"/>
<rect x="49.5" y="1.5" width="25" height="13" rx="4" stroke="currentColor" stroke-opacity=".4" fill="none"/>
<rect x="51" y="3" width="22" height="10" rx="2.7"/><path d="M76 5.5q4 2.5 0 5Z" opacity=".55"/></svg></div>`
const networks = {WA:'WhatsApp', IG:'Instagram', Msg:'Messenger'}
const chats = [
  [0,'Maya Bell','WA','9:40','Let’s take the early train!',2,'star'],
  [2,'Eli Brooks','IG','9:32','I found the perfect spot for Friday',1],
  [6,'Sunday Club','Msg','9:16','Nina: Who’s bringing coffee?',0,'mute'],
  [3,'June Park','WA','8:54',icon('wave',16)+' Voice message · 0:18',1],
  [5,'Theo Costa','Msg','8:21','You: See you there',0,'star'],
  [4,'The Flat','WA','Yesterday','Lou: '+icon('photo',16)+' Photo',0,'mute'],
  [7,'Nina Hayes','IG','Yesterday','That last one is my favourite'],
  ['SE','Sam Ellis','WA','Monday','You: Made it home!']
]
function row([p,name,n,time,preview,count,symbol],a){
  const net = a ? `<b class="badge ${n}">${n}</b>` : `<div class="net ${n}">${networks[n]}</div>`
  return `<div class="row ${count?'new':''}">
    <div class="portrait">${typeof p==='number'?photo(p):'<span class=initials>'+p+'</span>'}${a?net:''}</div>
    <div class="copy">
      <div class="name">${name}${symbol?icon(symbol,14):''}<time>${time}</time></div>
      <div class="snippet"><span>${preview}</span>${count?`<b class="count">${count}</b>`:''}</div>
      ${a?'':net}
    </div></div>`
}
const glass = (inside,cls='')=>`<div class="glass ${cls}">${inside}</div>`
const profile = glass(photo(8),'profile')
const search = glass(icon('search',22)+'Search','search')
function inbox(a){
  const action = glass(icon('write',25),'compose')
  if(a) return `
    <header><h1>Inbox</h1>${glass(icon('filter',23))}${profile}</header>
    <div class="scope">${['All',...Object.values(networks)].map(x=>`<span>${x}</span>`).join('')}</div>
    <div class="stream">${chats.map(c=>row(c,true)).join('')}</div>
    <footer>${search}${action}</footer>`
  const group = (title,rows)=>`<h2>${title}</h2><section>${rows.map(c=>row(c,false)).join('')}</section>`
  return `
    <header><h1>Inbox</h1>${glass('All networks '+icon('down',15),'networkMenu')}${profile}</header>
    ${group('Unread',chats.filter(c=>c[5]))}
    ${group('Recent',chats.filter(c=>!c[5]))}
    <footer>${glass(icon('star',21),'favs')}${search}${action}</footer>`
}
const heights = [4,7,13,9,16,24,17,8,6,11,15,12,10,19,25,21,11,5,7,14,9,18,24,17,13,11,7,5,12,17,12,9,5,10,17,20,14,5,8,4]
const audio = `<div class="audio"><b>${icon('play',16)}</b><div class="wave">${heights.map(h=>`<i style="height:${h}px"></i>`).join('')}</div>0:12</div>`
const scene = photo(1,'lake')
const heart = `<div class="reaction">${icon('heart',18)}</div>`
const unread = '<div class="unread">2 new messages</div>'
const who = (a)=>`<header>${glass(icon('back',23))}<div class="identity">${a?photo(0):''}<div>Maya Bell<div class="networkTitle">WhatsApp</div></div></div>${a?glass(icon('more')):photo(0)}</header>`
const studyComposer = `<footer>${glass(icon('plus',24))}${glass('Message'+icon('mic',22),'field')}</footer>`
const date = '<div class="day">Today, 9:12</div>'
function conversation(a,dock=studyComposer){
  let timeline
  if(a) timeline = `
    ${date}
    <div class="bubble">Still up for a hike on Sunday?</div>
    <div class="bubble mine">Absolutely. Where to?</div>
    <div class="media">${scene}${heart}</div>
    <div class="bubble">Found this lake near the trail.</div>
    <div class="bubble mine">Wow. Can we get there by train?</div>
    <div class="receipt">Read 9:36</div>
    ${unread}
    <div class="bubble voice">${audio}</div>
    <div class="bubble last">Let’s take the early train!</div>`
  else {
    const turn=(me,t,content)=>`<div class="turn ${me?'self':''}">${photo(me?8:0)}<div class="turnBody"><div class="by">${me?'You':'Maya'}<time>${t}</time></div>${content}</div></div>`
    timeline = `
      <div class="day">Today</div>
      ${turn(false,'9:12','Still up for a hike on Sunday?')}
      ${turn(true,'9:14','Absolutely. Where to?')}
      ${turn(false,'9:28','Found this lake near the trail.<div class="media">'+scene+heart+'</div>')}
      ${turn(true,'9:35','Wow. Can we get there by train?')}
      ${unread}
      ${turn(false,'9:40',audio+'Let’s take the early train!')}`
  }
  return who(a)+`<div class="timeline">${timeline}</div>`+dock
}
const [concept='a', screen='inbox']=location.search.slice(1).split('-')
const main = document.querySelector('main')
main.className=concept+' '+screen
main.innerHTML=statusBar+(screen==='inbox'?inbox(concept==='a'):conversation(concept==='a'))
