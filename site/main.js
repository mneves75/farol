import "@ui-sdk/web/tabs";
import "@ui-sdk/web/accordion";

const html = document.documentElement;
const pt = html.lang === "pt-BR";
const theme = document.querySelector("#theme");
theme.addEventListener("click",()=>{
  const next = html.dataset.theme === "dark" ? "light" : "dark";
  html.dataset.theme = next;
  try { localStorage.setItem("farol-theme",next); } catch {}
});
const copy = document.querySelector("button.copy");
let feedbackTimer;
let copyRequest = 0;
copy.addEventListener("click", async ()=>{
  const request = ++copyRequest;
  const code = document.querySelector("#start code");
  const label = copy.querySelector("span");
  let message;
  try {
    await navigator.clipboard.writeText(code.innerText);
    message = pt ? "Copiado" : "Copied";
  } catch {
    if (request !== copyRequest) return;
    getSelection()?.selectAllChildren(code);
    message = pt ? "Copie a seleção" : "Copy selection";
  }
  if (request !== copyRequest) return;
  clearTimeout(feedbackTimer);
  label.textContent = message;
  const status = document.querySelector("#copy-status");
  status.textContent = message;
  feedbackTimer = setTimeout(()=>{
    label.textContent = copy.dataset.copy;
    status.textContent = "";
  },2500);
});
const player = document.querySelector(".lesson video");
// preload="none" only covers the movie. The poster is a separate image request.
const poster = new IntersectionObserver(([entry])=>{
  if (!entry.isIntersecting) return;
  poster.disconnect();
  if (player.readyState === 0) player.poster = player.dataset.poster;
}, {rootMargin:"320px"});
poster.observe(player);
const dialog = document.querySelector("dialog");
const film = dialog.querySelector("video");
document.querySelector(".preview").addEventListener("click",async event=>{
  if (event.metaKey || event.ctrlKey || event.shiftKey || !dialog.showModal) return;
  event.preventDefault();
  player.pause();
  dialog.showModal();
  try { await film.play(); } catch { film.focus(); }
});
dialog.addEventListener("close",()=>{
  film.pause();
  film.load();
});
const chapters = Array.from(document.querySelectorAll(".chapter"));
let current;
function highlight(){
  const chapter=chapters.findLast(button=>Number(button.dataset.time) <= player.currentTime);
  if(!chapter || chapter === current) return;
  current?.removeAttribute("aria-current");
  chapter.setAttribute("aria-current","true");
  current=chapter;
}
for (const button of chapters) {
  button.addEventListener("click",async ()=>{
    player.currentTime = Number(button.dataset.time);
    try { await player.play(); } catch { player.focus(); }
  });
}
player.addEventListener("timeupdate",highlight);
highlight();
function syncLocale(){
  const section = location.hash.slice(1);
  document.querySelector("#locale").hash = ["flow","tutorial","start","guide"].includes(section) ? section : "";
}
syncLocale();
window.addEventListener("hashchange",syncLocale);
