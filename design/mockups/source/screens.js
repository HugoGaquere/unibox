// Shared drawings, photos, sample data and layout primitives come from studies.js.
Object.assign(drawings,{
  camera:'<rect x="2" y="6" width="20" height="15" rx="3"/><path d="M7 6l2-3h6l2 3"/><circle cx="12" cy="13" r="4"/>',
  file:'<path d="M3 19V5q0-2 2-2h5l3 3h7q2 0 2 2v11q0 2-2 2H5q-2 0-2-2Z M3 9h19"/>',
  right:'<path d="m9 5 7 7-7 7" stroke-width="2.6"/>',
  x:'<path d="M6 6l12 12M6 18 18 6" stroke-width="2.5"/>',
  tick:'<path d="m4 12 5 5L20 6" stroke-width="2.5"/>',
  alert:'<path d="M10 4Q12 .6 14 4l8 14q1.5 3-2 3H4q-3.5 0-2-3Z"/><path d="M12 9v5m0 3v.1" stroke-width="2.4"/>',
  archive:'<rect x="2" y="4" width="20" height="4" rx="1"/><path d="M4 8v11q0 1 1 1h14q1 0 1-1V8M9 12h6"/>',
  cloud:'<path d="M5 8Q-3 16 6 19H15M8 5a7 7 0 0 1 12 5q5 3 1 8M2 2l20 20"/>',
  reply:'<path d="M10 8V3l-8 9 8 8v-5q7-1 12 6Q22 9 10 8Z"/>',
  copy:'<rect x="8" y="8" width="13" height="14" rx="2.5"/><path d="M5 16q-2 0-2-2V5q0-3 3-3h8q2 0 2 3"/>',
  trash:'<path d="M3 6h18M9 6V3h6v3M5 6l1 14q0 1 2 1h8q2 0 2-1l1-14M10 10v7m4-7v7"/>',
  share:'<path d="M8 9H4v12h16V9h-4M12 15V2m-4 4 4-4 4 4"/>',
  person:'<circle cx="12" cy="7" r="4"/><path d="M3 21q0-7 9-7t9 7Z"/>',
  moon:'<path d="M21 15A10 10 0 0 1 9 3a9.5 9.5 0 1 0 12 12Z"/>',
  storage:'<ellipse cx="12" cy="6" rx="9" ry="3.5"/><path d="M3 6v12a9 3.5 0 0 0 18 0V6M3 12a9 3.5 0 0 0 18 0"/>',
  bell:'<path d="M3 17q2-2 2-7a7 7 0 0 1 14 0q0 5 2 7ZM10 20q2 3 4 0"/>',
  link:'<path d="m10 7 3-3a5 5 0 0 1 7 7l-4 4q-3 2-6-1m4 3-3 3a5 5 0 0 1-7-7l4-4q3-2 6 1"/>',
  inbox:'<path d="M2 13l4-9h12l4 9v7H2ZM2 13h6q1 6 8 0h6"/>',
  edit:'<path d="m3 21 1-5L18 2l4 4L8 20ZM15 5l4 4"/>',
  expand:'<path d="M3 10V3h7M14 21h7v-7"/>'
})
const [mode='light',page='inbox']=location.search.slice(1).split('/')
const close=glass(icon('x')), back=glass(icon('back')), arrow=icon('right',15)
const nav=(title,lead=back,end='<i></i>')=>`<header class="nav">${lead}<b>${title}</b>${end}</header>`
const titleBar=(title,end='')=>`<header><h1>${title}</h1>${end}</header>`
const set=(name,body,note='')=>(name?`<h2>${name}</h2>`:'')+`<section>${body}</section>`+(note?`<p class="note">${note}</p>`:'')
const line=(label,value='',symbol='',end=arrow,cls='')=>`<div class="line ${cls}">${symbol?icon(symbol,21):''}<div>${label}</div><span>${value}</span>${end}</div>`
const button=(text,cls='')=>`<div class="button ${cls}">${text}</div>`
const person=(n,name,subtitle='',end=arrow)=>`<div class="person">${photo(n)}<div>${name}${subtitle?`<small>${subtitle}</small>`:''}</div>${end}</div>`
const spin='<i class="spinner"></i>'
const logo='<img class="logo" src="../../icon/pip.svg" alt="Pip">'
const note=t=>`<p class="note">${t}</p>`
const banner=(name,info,symbol='alert',cls='')=>`<div class="banner ${cls}">${symbol==='spinner'?spin:icon(symbol)}<div><b>${name}</b><small>${info}</small></div>${cls?'':arrow}</div>`
const lost=banner('WhatsApp needs attention','Messages have stopped. Reconnect')
const empty=(sym,name,text,action='')=>`<div class="empty">${sym==='spinner'?spin:icon(sym,48)}<h3>${name}</h3><div>${text}</div>${action?button(action):''}</div>`
const baseList=inbox(true)
const inboxTop=baseList.slice(0,baseList.indexOf('<div class="stream">'))
const toolbar=baseList.slice(baseList.indexOf('<footer>'))
const list=(name,items)=>set(name,items.map(c=>row(c,true)).join(''))
const root=inboxTop+list('Unread',chats.filter(c=>c[5]))+list('Recent',chats.filter(c=>!c[5]))+toolbar
const short=inboxTop+list('Unread',[chats[0],chats[1]])
const composer = `<footer>${glass(icon("plus",24))}${glass("Message","field")}${glass(icon("mic",22),"mic")}</footer>`
const chatHead=who(true)
const msg=(s,c='')=>`<div class="bubble ${c}">${s}</div>`
const receipt=(s,c='')=>`<div class="receipt ${c}">${s}</div>`
const send=glass(icon('send',21),'compose')
const quote=(name,text)=>`<div class="quote"><b>${name}</b>${text}</div>`
const timeLine=(s)=>`<div class="timeline">${s}</div>`
const groupHead=chatHead.replace('Maya Bell','Sunday Club').replace('WhatsApp','Messenger · 6 people').replace(photo(0),photo(6))
const groupMsg=(n,who,what)=>`<div class="groupMsg">${photo(n)}<div><small>${who}</small>${msg(what)}</div></div>`
const groupText=timeLine(date+groupMsg(5,'Theo','Meet by the fountain at ten?')+msg('I’ll be there a little early.','mine')+groupMsg(2,'Eli','I’ll bring the pastries.')+groupMsg(7,'Nina',quote('Theo','Meet by the fountain at ten?')+'That works for me.')+groupMsg(7,'','Who’s bringing coffee?'))
const fieldContext=(who,text)=>'<div class="fieldContext">'+quote(who,text)+icon('x',17)+'</div>'
const groupComposer='<footer>'+glass(icon('plus'))+glass(fieldContext('Nina','Who’s bringing coffee?')+'I’ll bring a flask.','field draft contextField')+send+'</footer>'
const spot=(name,symbol='x')=>glass(icon('search',21)+name+icon(symbol,17),'search active')
const endSearch=(value)=>`<footer>${spot(value)}${close}</footer>`
const menu=(rows,cls='')=>`<div class="pop ${cls}">${rows.map(([t,s,c])=>line(t,'','',s?icon(s,20):'',c)).join('')}</div>`
const overlay=(base,content,cls='')=>`<div class="behind">${base}</div><div class="overlay ${cls}">${content}</div>`
const mark=t=>`<mark>${t}</mark>`
const networksMenu=menu([['Inbox','tick'],['Favourites','star'],['Archived','archive','break']],'nets')
const alert=(t,d,cta)=>`<div class="dialog"><b>${t}</b><small>${d}</small><div><span>Cancel</span><strong class="bad">${cta}</strong></div></div>`
const settingsHead=nav('Settings',close)
const health=set('Networks',line('WhatsApp','Needs attention','alert',arrow,'warn')+line('Instagram','No problems reported','link')+line('Messenger','No problems reported','link'))
const settings=settingsHead+set('',person(8,'Robin Reed','@robin:example.org'))+health+set('Preferences',line('Appearance','System','moon')+line('Storage','1.2 GB','storage'))+note('Favourites, muted chats and the archive are managed in Pip.')+set('',line('Sign out','','','','bad'))
const lookup=nav('New chat',close)+set('',line('Network','Instagram','',icon('down',17)))+glass(icon('search',20)+'june.park'+icon('x',16),'lookup')
const found=set('On Instagram',person(3,'June Park','@june.park  ·  Instagram'))+note('You’ll send messages to this Instagram account.')
const people=person(8,'Robin Reed','You')+person(7,'Nina Hayes')+person(5,'Theo Costa')
const networkScope=inboxTop.slice(inboxTop.indexOf('<div class="scope">'))
const snippet=(n,name,network,t,text)=>`<div class="result">${photo(n)}<div><div class="name">${name}<time>${t}</time></div><div>${text}</div><small class="${network}">${networks[network]}</small></div></div>`
const actNative=line('Open in Messenger','','','','tint')
const screens={
  inbox:root,
  chat:conversation(true,composer),
  group:groupHead+groupText+groupComposer,
  'filters':overlay(root,networksMenu),
  'chat-actions':overlay(root,`<section>${row(chats[0],true)}</section>`+menu([['Mark as read','tick'],['Remove favourite','star'],['Mute','mute'],['Archive','archive']]),'actions'),
  'unread-large':inboxTop.replace(networkScope,glass('All networks '+icon('down',17),'networkMenu'))+set('Unread',[chats[0],chats[1]].map(([p,name,n,t,s,count])=>`<div class="bigrow"><div>${photo(p)}<b>${name}</b><b class="count">${count}</b></div><p>${s}</p><small class="${n}">${networks[n]}<time>${t}</time></small></div>`).join(''))+toolbar,
  'disconnected':inboxTop+lost+list('Unread',[chats[0],chats[1],chats[3]])+list('Recent',[chats[2],chats[4]])+toolbar,
  offline:inboxTop+banner('Offline','Showing chats saved at 9:34.','cloud','quiet')+list('Unread',[chats[1],chats[3]])+list('Recent',[chats[2],chats[4],chats[5]])+toolbar,
  reconnecting:inboxTop+banner('Reconnecting…','Last synced at 9:34.','spinner','quiet')+list('Unread',[chats[1],chats[3]])+list('Recent',[chats[2],chats[4],chats[5]])+toolbar,
  empty:inboxTop+empty('inbox','No chats yet','Start a conversation or check your connected networks.','New chat')+toolbar,
  error:titleBar('Inbox',profile)+empty('alert','Can’t load chats','Your server isn’t responding. Check your connection and try again.','Try again'),
  'sign-in':`<div class="welcome">${logo}<h1>Pip</h1>Sign in to your Matrix server.</div>`+set('',line('Server','matrix.example.org','','','input')+line('Username','robin','','','input')+line('Password','••••••••••••','','','input'))+button('Sign in')+note('Your password goes to your Matrix server. Pip doesn’t save it.'),
  sync:`<div class="welcome">${logo}<h1>Syncing chats</h1><p>Recent chats will appear first. Older messages may take longer.</p>${spin}</div>`,
  'message-actions':overlay(conversation(true,composer),`<div class="reactbar">${icon('heart',26)}<span>👍</span><span>😂</span><span>😮</span><span>😢</span>${icon('plus')}</div>`+msg('Wow. Can we get there by train?','mine')+menu([['Reply','reply'],['Copy','copy'],['Edit','edit'],['Delete','trash','bad break']]),'messagePop'),
  'sending':chatHead+timeLine(date+msg('I’ll book the tickets now.')+receipt('Edited','left')+msg('Message deleted','deleted')+msg('I’ll get the return tickets.','mine')+receipt('Sent to server 9:32')+banner('WhatsApp couldn’t send this','Open the bridge chat for details.')+msg('Can you try the 7:45?','mine')+receipt('Failed to send','bad')+'<div class="retry">Retry <span>Delete</span></div>'+msg('The later one works too.','mine')+receipt('Sending…'))+composer,
  'media':nav('Maya Bell',close,glass(icon('more')))+'<center>Today, 9:28</center>'+photo(1,'full')+`<footer>${glass(icon('share'))}${glass(icon('expand'))}</footer>`,
  search:titleBar('Search')+networkScope+set('Chats',person(6,'Sunday '+mark('Club'),'Messenger'))+set('People',person(2,'Eli Brooks','@eli.'+mark('club')+'  ·  Instagram'))+set('Messages',snippet(0,'Maya Bell','WA','Yesterday','Is the hiking '+mark('club')+' still meeting?')+snippet(5,'Theo Costa','Msg','Tue','I left my bag at the '+mark('club')+'.'))+note('Indexing messages on this iPhone… Older messages may be missing.')+endSearch('club'),
  'search-hit':chatHead+timeLine('<div class="day">Yesterday, 18:02</div>'+msg('I’m free this weekend.','mine')+msg('Is the hiking '+mark('club')+' still meeting?','hit')+msg('Only on Saturdays now.','mine')+msg('How about Sunday instead?','after')+date+msg('Still up for a hike on Sunday?')+msg('Absolutely. Where to?','mine')+'<div class="media">'+scene+'</div>')+glass('Latest '+icon('down',16),'jump')+composer,
  'new-chat':nav('New chat',close)+set('Choose a network',line('WhatsApp','Phone number')+line('Instagram','Name or username')+line('Messenger','Name or username'))+note('Pip sends your search to the bridge for the network you choose.'),
  lookup:lookup+found,
  'lookup-loading':lookup+empty('spinner','Searching Instagram…',''),
  'lookup-empty':lookup+empty('search','No match found','Check the username or try another network.'),
  'lookup-disconnected':nav('New chat',close)+set('',line('Network','WhatsApp','',icon('down',17)))+lost+note('Choose another network or reconnect WhatsApp to start a chat.'),
  details:nav('Chat details')+`<div class="hero">${photo(6)}<h3>Sunday Club</h3><small class="Msg">Messenger · 6 people</small></div>`+set('',line('Favourite','<i class="toggle"></i>','star','')+line('Mute','Until turned off','mute')+line('Shared media','38','photo'))+note('Favourites, mute and archive apply in Pip only.')+set('Members',people+line('See all 6','','',arrow,'tint'))+set('',line('Network','Messenger','link')+actNative),
  settings,
  'network':nav('WhatsApp')+banner('Needs attention','Sign-in needed','alert','expired')+set('',line('Reconnect','','',''+arrow,'tint')+line('Open bridge chat','','reply'))+set('How messages travel', '<div class="prose">The WhatsApp bridge on your Matrix server decrypts messages to relay them between networks.</div>')+note('Your saved chats are still available. New WhatsApp messages won’t arrive until you reconnect.'),
  reconnect:nav('Reconnect')+`<div class="instructions"><h1>Link WhatsApp</h1><p>Use a second screen to display the QR code for your phone.</p>${['Open your bridge chat in a Matrix client on another screen.','Send “login” to the WhatsApp bridge there to get a QR code.','On this iPhone, open WhatsApp → Settings → Linked Devices → Link a Device. Scan the code.','Return to Pip when the bridge confirms your sign-in.'].map((s,i)=>'<div><b>'+(i+1)+'</b>'+s+'</div>').join('')}</div>`+button('Open bridge chat'),
  'appearance':nav('Appearance')+set('Theme',line('System','','',icon('tick'),'tint')+line('Light','','','')+line('Dark','','',''))+note('System follows the appearance of your iPhone.')+set('Preview',row(chats[0],true))+timeLine(msg('Still up for a hike on Sunday?')+msg('Absolutely. Where to?','mine')),
  'storage':nav('Storage')+`<div class="usage"><h1>1.2 GB</h1>Used on this iPhone<div></div></div>`+set('',line('Cached media','900 MB','photo','')+line('Messages and index','300 MB','storage',''))+set('',line('Clear media cache','','','','bad'))+note('This removes downloaded copies from this iPhone. You’ll need a connection to download them again. Your messages and drafts stay here.'),
  'account':nav('Account')+`<div class="hero">${photo(8)}<h3>Robin Reed</h3>@robin:example.org</div>`+set('',line('Server','matrix.example.org','','')+line('Version','1.0','',''))+set('',line('Sign out','','','','bad')),
  'sign-out':overlay(settings,alert('Sign out of Pip?','This removes local chat data from this iPhone. Make sure you can restore encrypted history before signing out.','Sign out'))
}
const mutedRow=row(chats[2],true).replace('coffee?</span></div>','coffee?</span><i class="quietDot"></i></div>')
const swipe='<div class="swipe"><div>'+icon('mute')+'Mute</div><div>'+icon('archive')+'Archive</div></div>'
const clip=timeLine(date+msg('Still up for a hike on Sunday?')+msg('Absolutely. Where to?','mine')+'<div class="media">'+scene+heart+'</div>'+msg('Found this lake near the trail.'))
const recording=glass('<i></i>'+audio.match(/<div class="wave">.*?<\/div>/)[0].replace(/(<i [^>]+><\/i>){16}/,'')+'0:08','field')
const many=[chats[0],chats[1],chats[3],[5,'Theo Costa','Msg','8:21','I’ll bring the pastries.',2,'star']]
Object.assign(screens,{
  favourites:inboxTop.replace('Inbox','Favourites')+list('Unread',[chats[0]])+list('Recent',[chats[4]])+toolbar,
  archived:nav('Archived')+networkScope+list('Recent',[chats[5],chats[7]])+note('Archived chats stay here when new messages arrive. Swipe left to return a chat to the inbox.'),
  'filtered':inboxTop.replace('<span>Messenger','<span class=selected>Messenger')+set('Recent',mutedRow+row(chats[4],true))+toolbar,
  'swipe':short.replace('</section>',swipe+'</section>')+set('Recent',mutedRow+row(chats[4],true)+row(chats[5],true))+toolbar,
  many:inboxTop+set('Unread',many.map(c=>row(c,true)).join('')+line('See all 12 unread chats','','',arrow,'more'))+set('Recent',mutedRow)+toolbar,
  recording:chatHead+clip+timeLine(msg('That’s beautiful!','mine'))+'<small class="pause">Tap stop to review</small><footer>'+glass(icon('trash'))+recording+glass('<i></i>','stop')+'</footer>',
  'paused-chat':chatHead+lost+clip+note('Draft saved. Reconnect WhatsApp to send.')+'<footer>'+glass('What time should we leave?','field draft')+'</footer>',
  shared:nav('Shared media')+'<div class="tabs"><span>Photos</span><span>Files</span><span>Links</span></div><h2>This week</h2><div class="mosaic">'+[6,1,7].map(n=>photo(n)).join('')+'</div><h2>December</h2><div class="mosaic">'+[4,5,3].map(n=>photo(n)).join('')+'</div>'
})
const isChat=['chat','group','sending','message-actions','search-hit','recording','paused-chat'].includes(page)
const isList=['inbox','many','swipe','filters','filtered','empty','unread-large','favourites','archived','disconnected','chat-actions','offline','reconnecting','search','error'].includes(page)
main.className='final '+mode+' view-'+page+(isChat?' chat':isList?' plainList':' forms')
main.innerHTML=statusBar+(screens[page] || "")
