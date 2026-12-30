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
copy.addEventListener("click", async ()=>{
  const code = document.querySelector("#start code");
  const label = copy.querySelector("span");
  try {
    await navigator.clipboard.writeText(code.innerText);
    label.textContent = pt ? "Copiado" : "Copied";
  } catch {
    const selection = getSelection();
    selection.selectAllChildren(code);
    label.textContent = pt ? "Copie a seleção" : "Copy selection";
  }
  const status = document.querySelector("#copy-status");
  status.textContent = label.textContent + ". ";
  setTimeout(()=>{
    label.textContent = copy.dataset.copy;
    status.textContent = "";
  },2500);
});
const player = document.querySelector(".lesson video");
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
  film.currentTime = 0;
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
const locale = document.querySelector("#locale");
locale.addEventListener("click",()=>{
  const section = location.hash.slice(1);
  if (["flow","tutorial","start","guide"].includes(section)) locale.hash = section;
});
