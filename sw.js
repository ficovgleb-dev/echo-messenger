const CACHE_NAME="echo-shell-v2";
const APP_SHELL=["./","./manifest.webmanifest","./echo-icon.svg"];
self.addEventListener("install",event=>event.waitUntil((async()=>{const cache=await caches.open(CACHE_NAME);await cache.addAll(APP_SHELL);await self.skipWaiting();})()));
self.addEventListener("activate",event=>event.waitUntil((async()=>{const keys=await caches.keys();await Promise.all(keys.filter(k=>k.startsWith("echo-shell-")&&k!==CACHE_NAME).map(k=>caches.delete(k)));await self.clients.claim();})()));
self.addEventListener("fetch",event=>{
 const req=event.request;if(req.method!=="GET")return;const url=new URL(req.url);if(url.origin!==self.location.origin)return;
 if(req.mode==="navigate"){event.respondWith((async()=>{try{const response=await fetch(req);if(response.ok){const cache=await caches.open(CACHE_NAME);await cache.put("./",response.clone());}return response;}catch(_){return (await caches.match("./"))||Response.error();}})());return;}
 if(["manifest.webmanifest","echo-icon.svg"].some(name=>url.pathname.endsWith("/"+name)))event.respondWith(caches.match(req).then(hit=>hit||fetch(req)));
});
self.addEventListener("push",event=>{let p={};try{p=event.data?event.data.json():{};}catch(_){p={body:event.data?event.data.text():"Новое сообщение"};}event.waitUntil(self.registration.showNotification(p.title||"ECHO",{body:p.body||"У вас новое сообщение",icon:p.icon||"./echo-icon.svg",badge:p.badge||"./echo-icon.svg",tag:p.tag||"echo-message",renotify:true,data:{url:p.url||"./"}}));});
self.addEventListener("notificationclick",event=>{event.notification.close();const target=new URL(event.notification.data?.url||"./",self.location.origin).href;event.waitUntil((async()=>{const wins=await self.clients.matchAll({type:"window",includeUncontrolled:true});for(const c of wins){if("focus"in c){await c.focus();if("navigate"in c)await c.navigate(target);return;}}if(self.clients.openWindow)await self.clients.openWindow(target);})());});