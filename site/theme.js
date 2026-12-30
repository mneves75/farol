const preferred = matchMedia("(prefers-color-scheme: dark)");
function setInitialTheme() {
  let mode;
  try { mode = localStorage.getItem("farol-theme"); } catch {}
  document.documentElement.dataset.theme = ["light","dark"].includes(mode) ? mode : (preferred.matches ? "dark" : "light");
}
setInitialTheme();
preferred.addEventListener("change", setInitialTheme);
