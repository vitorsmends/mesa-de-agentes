"use strict";

const $ = (id) => document.getElementById(id);
const names = { codex: "Codex", agy: "Antigravity" };
const bridge = (action, fields = {}) => window.webkit.messageHandlers.mesa.postMessage({ action, ...fields });
let chats = [];
let profile = "";
let device = "";
let active = null;
let installed = {};
const jobs = new Map();
const models = { codex: [], agy: [] };
let monitor = null;
let compact = false;

function isAppTask(prompt) {
  const text = prompt.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
  if (/\b(nao|nunca|sem)\s+(?:abrir|abr[aie]|acess[aer]|us[ea]r?|cliqu[eai])\b/.test(text)) return false;
  const interfaceAction = /\b(acesse|acessa|acessar|abra|abre|abrir|use|usar|navegue|navegar|clique|clicar|entre|entrar|va|visite|preencha|pesquise|interaja|interagir|open|access|click|browse|navigate|visit)\b/;
  const app = /\b(safari|chrome|firefox|edge|brave|browser|navegador|finder|mail|outlook|slack|whatsapp|overleaf|excel|word|pages|keynote|aplicativo|app|programa|interface grafica)\b|https?:\/\//;
  return interfaceAction.test(text) && app.test(text);
}

function setMonitor(job, force = false) {
  if (monitor === job || !job) return;
  monitor = job;
  if (force || !compact) bridge("compact", { enabled: true });
  renderMonitor();
}

function renderMonitor() {
  $("monitorStatus").textContent = monitor
    ? names[monitor.tool] + " · " + (monitor.done ? "Execução encerrada" : "Em execução")
    : "Nenhuma execução em andamento";
  $("activity").replaceChildren(...(monitor?.activity || []).slice(-6).map((event) => {
    const row = document.createElement("li");
    const time = document.createElement("time");
    time.textContent = event.time;
    row.append(time, document.createTextNode(event.text));
    return row;
  }));
  $("monitorResponse").textContent = monitor?.output || (monitor?.done ? monitor.response.text : "");
  $("monitorStop").hidden = !monitor || monitor.done;
}

function addActivity(job, text) {
  job.activity.push({ text, time: new Date().toLocaleTimeString("pt-BR") });
  if (job.activity.length > 30) job.activity.shift();
  if (monitor === job) renderMonitor();
}

function recordAction(job, event) {
  const item = event.item;
  const step = event.step_update;
  let phase;
  let label;
  let interfaceTool;
  if (item && ["item.started", "item.completed"].includes(event.type)) {
    phase = event.type === "item.started" ? "Iniciou" : "Terminou";
    const labels = {
      command_execution: "comando local",
      file_change: "alteração de arquivo",
      web_search: "busca na web",
      mcp_tool_call: [item.server, item.tool].filter(Boolean).join(" / ") || "ferramenta conectada",
    };
    label = labels[item.type];
    interfaceTool = item.type === "mcp_tool_call" && /computer.use|browser|playwright/i.test(label);
    if (item.status === "failed") phase = "Falhou";
  } else if (step?.step_type === "tool" && ["ACTIVE", "DONE"].includes(step.state)) {
    phase = step.state === "ACTIVE" ? "Iniciou" : "Terminou";
    label = step.tool_name || "ferramenta";
    interfaceTool = /computer.use|browser|playwright/i.test(label);
    if (step.tool_info?.error) phase = "Falhou";
  }
  if (label) {
    const entry = phase + " · " + label.slice(0, 100);
    if (job.activity.at(-1)?.text !== entry) addActivity(job, entry);
  }
  if (interfaceTool && !job.monitorDismissed && (!monitor || monitor.done)) setMonitor(job);
}


function save() {
  bridge("save", { chats: chats.filter((chat) => chat.messages.length) });
}

function newChat() {
  const prior = active;
  active = {
    id: crypto.randomUUID(), profile, device, tool: prior?.tool ?? "codex",
    path: prior?.path ?? "", model: prior?.model ?? "", title: "Nova conversa",
    session: "", messages: [], tokens: 0, agyReported: 0,
  };
  render();
}

function renderHistory() {
  $("chats").replaceChildren();
  for (const chat of chats.filter((item) => item.profile === profile).reverse()) {
    const button = document.createElement("button");
    button.textContent = chat.title;
    button.title = [names[chat.tool], chat.device, chat.path].filter(Boolean).join(" · ");
    button.setAttribute("aria-current", String(chat === active));
    button.onclick = () => { active = chat; $("prompt").value = ""; render(); };
    $("chats").append(button);
  }
}

function activeJob() {
  return [...jobs.values()].find((job) => job.chat === active);
}

function renderMessages() {
  const area = $("messages");
  const atBottom = area.scrollHeight - area.scrollTop - area.clientHeight < 70;
  area.replaceChildren();
  if (!active.messages.length) {
    const empty = document.createElement("div");
    empty.className = "empty";
    empty.textContent = active.path
      ? "Escreva sua primeira mensagem para começar."
      : "Escolha a pasta do projeto para começar.";
    area.append(empty);
  }
  for (const message of active.messages) {
    const bubble = document.createElement("article");
    bubble.className = "bubble " + message.role;
    const label = document.createElement("small");
    label.textContent = message.role === "user" ? active.profile : names[active.tool];
    bubble.append(label, document.createTextNode(message.text));
    if (typeof message.tokens === "number") {
      const usage = document.createElement("small");
      usage.textContent = message.tokens.toLocaleString("pt-BR") + " tokens nesta resposta";
      bubble.append(usage);
    }
    area.append(bubble);
  }
  if (atBottom || area.dataset.chat !== active.id) area.scrollTop = area.scrollHeight;
  area.dataset.chat = active.id;
}

function renderModels() {
  if (!active) return;
  $("models").replaceChildren(...models[active.tool].map((name) => {
    const option = document.createElement("option");
    option.value = name;
    return option;
  }));
}

function render() {
  if (!active) return;
  const busy = activeJob();
  $("profile").textContent = profile + " · Trocar";
  $("title").textContent = active.title;
  $("folderName").textContent = active.path || "Nenhuma pasta selecionada";
  $("folderName").title = active.path;
  $("tool").value = active.tool;
  $("model").value = active.model;
  $("tool").disabled = Boolean(active.messages.length);
  $("folder").disabled = Boolean(active.messages.length);
  $("model").disabled = Boolean(busy);
  $("send").disabled = Boolean(busy) || !active.path || !installed[active.tool];
  $("stop").hidden = !busy;
  $("notice").textContent = !installed[active.tool] ? names[active.tool] + ": CLI não encontrada neste Mac." : "";
  renderModels();
  renderHistory();
  renderMessages();
}

function request(tool, action) {
  if ([...jobs.values()].some((job) => job.tool === tool && job.action === action)) return;
  const id = crypto.randomUUID();
  jobs.set(id, { tool, action, lines: [] });
  bridge(action, { tool, id });
}

function showQuotas() {
  for (const tool of Object.keys(names)) {
    $(tool + "Usage").textContent = "Consultando a conta…";
    request(tool, "usage");
  }
  renderLocalUsage();
}

function renderLocalUsage() {
  $("localTitle").textContent = "Tokens registrados neste Mac";
  $("localUsage").replaceChildren(...["Mendes", "Bianca"].map((person) => {
    const line = document.createElement("p");
    const totals = Object.fromEntries(Object.keys(names).map((tool) => [
      tool, chats.filter((chat) => chat.profile === person && chat.tool === tool)
        .reduce((total, chat) => total + (chat.tokens || 0), 0),
    ]));
    line.textContent = person + " · " + Object.keys(names)
      .map((tool) => names[tool] + " " + totals[tool].toLocaleString("pt-BR")).join(" · ");
    return line;
  }));
}

function renderCodexQuota(result) {
  const views = Object.values(result.rateLimitsByLimitId || {});
  if (!views.length && result.rateLimits) views.push(result.rateLimits);
  const slots = views.flatMap((view) =>
    [view.primary, view.secondary].filter((slot) => typeof slot?.usedPercent === "number")
      .map((slot) => ({ slot, name: view.limitName || view.limitId || "Codex" })));
  $("codexUsage").replaceChildren();
  if (!slots.length) $("codexUsage").textContent = "A conta não retornou cotas.";
  for (const { slot, name } of slots) {
    const label = document.createElement("label");
    label.className = "meter";
    const duration = slot.windowDurationMins;
    const interval = duration ? (duration % 60 === 0 ? duration / 60 + " h" : duration + " min") : "";
    const reset = slot.resetsAt ? " · Renova " + new Date(slot.resetsAt * 1000).toLocaleString("pt-BR") : "";
    label.textContent = [name, interval, slot.usedPercent + "% usado"].filter(Boolean).join(" · ") + reset;
    const progress = document.createElement("progress");
    progress.max = 100;
    progress.value = slot.usedPercent;
    label.append(progress);
    $("codexUsage").append(label);
  }
}

function send() {
  const prompt = $("prompt").value.trim();
  if (!prompt || $("send").disabled) return;
  const chat = active;
  if (!chat.messages.length) {
    chat.title = prompt.replace(/\s+/g, " ").slice(0, 68);
    chats.push(chat);
  }
  chat.model = $("model").value.trim();
  chat.messages.push({ role: "user", text: prompt });
  const response = { role: "agent", text: "Aguardando resposta…" };
  chat.messages.push(response);
  const job = { chat, tool: chat.tool, action: "run", lines: [], response, output: "", final: false, activity: [] };
  jobs.set(chat.id, job);
  addActivity(job, "Pedido enviado");
  if (isAppTask(prompt)) setMonitor(job);
  $("prompt").value = "";
  save();
  render();
  const context = tex && !$("editor").hidden && tex.path.startsWith(chat.path.replace(/\/$/, "") + "/")
    ? "\n\nDocumento LaTeX aberto no editor: " + tex.path
    : "";
  bridge("run", { id: chat.id, tool: chat.tool, path: chat.path, model: chat.model, session: chat.session, prompt: prompt + context });
}

function handleChat(job, event) {
  const { chat, response } = job;
  const previousSession = chat.session;
  recordAction(job, event);
  if (job.tool === "codex") {
    if (event.type === "thread.started" && event.thread_id) chat.session = event.thread_id;
    if (event.type === "item.completed" && event.item?.type === "agent_message") {
      job.output += (job.output ? "\n\n" : "") + event.item.text;
    }
    if (event.type === "turn.completed") {
      job.final = true;
      if (event.usage) {
        response.tokens = (event.usage.input_tokens || 0) + (event.usage.output_tokens || 0);
        chat.tokens += response.tokens;
      }
    }
    if (event.type === "turn.failed" || event.type === "error") {
      job.error = event.error?.message || event.message || "O Codex não concluiu a resposta.";
    }
  } else {
    if (event.event === "init" && event.conversation_id) chat.session = event.conversation_id;
    const step = event.step_update;
    if (event.event === "step_update" && step?.step_type === "agent_response" && step.text_delta) {
      job.output += step.text_delta;
    }
    const result = event.result;
    if (event.event === "result" && result) {
      chat.session = result.conversation_id || chat.session;
      job.output = result.response || job.output;
      job.final = result.status === "SUCCESS";
      if (!job.final) job.error = result.error?.message || result.message || "O Antigravity não concluiu a resposta.";
      const tokens = result.usage?.total_tokens;
      if (typeof tokens === "number") {
        response.tokens = Math.max(0, tokens - chat.agyReported);
        chat.tokens += response.tokens;
        chat.agyReported = tokens;
      }
    }
  }
  if (job.output) response.text = job.output;
  if (chat.session !== previousSession || job.final) save();
  if (active === chat) renderMessages();
  if (monitor === job) renderMonitor();
}

function parseLine(line) {
  try { return JSON.parse(line); } catch { return null; }
}

function finish(job, event) {
  if (job.action === "usage") {
    const error = event.text || job.rpc?.error?.message;
    if (job.tool === "codex" && job.rpc?.result && !error) {
      renderCodexQuota(job.rpc.result);
    } else {
      $(job.tool + "Usage").textContent = error || (job.tool === "agy" && event.code === 0
        ? job.lines.join("\n") || "A conta não retornou cotas."
        : "Não foi possível consultar as cotas. Verifique a sessão da CLI.");
    }
    return;
  }
  if (job.action === "models") {
    if (job.tool === "codex") {
      const available = (job.rpc?.result?.data || []).filter((item) => !item.hidden).map((item) => item.model);
      if (available.length) models.codex = available;
    } else if (event.code === 0) {
      models.agy = [...new Set(job.lines.flatMap((line) =>
        line.match(/\b(?:gemini|claude|gpt|openai|deepseek|qwen|kimi|glm)-[a-z0-9-]+(?:\.[a-z0-9-]+)*/gi) || []))];
    }
    renderModels();
    return;
  }
  const { response } = job;
  if (job.error || event.text || event.code !== 0 || !job.final) {
    const detail = job.stopped ? "Execução interrompida." :
      (event.text || job.error || job.lines.slice(-3).join("\n") || "A CLI encerrou antes de concluir a resposta.");
    response.role = "error";
    response.text = [job.output, detail].filter(Boolean).join("\n\n");
  } else {
    response.text = job.output || "A execução terminou sem uma mensagem de texto.";
  }
  job.done = true;
  addActivity(job, response.role === "error" ? "Execução encerrada com aviso" : "Resposta concluída");
  save();
  render();
  if ($("usagePanel").open) renderLocalUsage();
}

window.receive = (event) => {
  if (event.kind === "load") {
    chats = event.chats;
    installed = event.installed;
    device = event.device;
    models.codex = event.codexModels || [];
    request("codex", "models");
    $("profiles").showModal();
    return;
  }
  if (event.kind === "folder" && active?.id === event.id) {
    active.path = event.path;
    render();
    $("prompt").focus();
    return;
  }
  if (event.kind === "compact") {
    compact = event.enabled;
    document.body.classList.toggle("compact", compact);
    $("monitor").hidden = !compact;
    renderMonitor();
    return;
  }
  if (event.kind === "notice") {
    $("notice").textContent = event.text;
    return;
  }
  const job = jobs.get(event.id);
  if (!job) return;
  if (event.kind === "line") {
    const data = parseLine(event.line);
    if (job.chat && data) handleChat(job, data);
    else if (data?.id === 2) job.rpc = data;
    else if (!data && event.line.trim()) job.lines.push(event.line);
    return;
  }
  jobs.delete(event.id);
  finish(job, event);
};

$("profiles").addEventListener("cancel", (event) => { if (!profile) event.preventDefault(); });
for (const button of document.querySelectorAll("[data-profile]")) {
  button.onclick = () => {
    const next = button.dataset.profile;
    if (next !== profile) {
      profile = next;
      active = chats.findLast((chat) => chat.profile === profile) || null;
      $("prompt").value = "";
      if (!active) newChat();
      else render();
    }
    $("profiles").close();
    if (!models[active.tool].length) request(active.tool, "models");
  };
}
$("profile").onclick = () => $("profiles").showModal();
$("new").onclick = () => { $("prompt").value = ""; newChat(); };
$("folder").onclick = () => bridge("folder", { id: active.id, path: active.path });
$("tool").onchange = () => {
  active.tool = $("tool").value;
  active.model = "";
  render();
  if (!models[active.tool].length) request(active.tool, "models");
};
$("model").onchange = () => { active.model = $("model").value.trim(); };
$("composer").onsubmit = (event) => { event.preventDefault(); send(); };
$("prompt").onkeydown = (event) => {
  if ((event.metaKey || event.ctrlKey) && event.key === "Enter") { event.preventDefault(); send(); }
};
$("stop").onclick = () => {
  const job = activeJob();
  if (job) { job.stopped = true; bridge("stop", { id: active.id }); }
};
$("compactOpen").onclick = () => {
  const job = activeJob();
  if (job) monitor = job;
  bridge("compact", { enabled: true });
};
$("compactClose").onclick = () => {
  if (monitor) monitor.monitorDismissed = true;
  monitor = null;
  bridge("compact", { enabled: false });
};
$("monitorStop").onclick = () => {
  if (monitor && !monitor.done) {
    monitor.stopped = true;
    bridge("stop", { id: monitor.chat.id });
  }
};
$("usage").onclick = () => { $("usagePanel").showModal(); showQuotas(); };
$("closeUsage").onclick = () => $("usagePanel").close();
$("refresh").onclick = showQuotas;

let tex = null;
let compiling = false;
let savedSource = "";
let texLines = [];
function confirmDiscard() {
  return $("source").value === savedSource || window.confirm("Descartar as alterações não salvas do editor?");
}
function toggleEditor(open) {
  $("editor").hidden = !open;
  document.body.classList.toggle("editing", open);
}
function updateTexControls() {
  for (const id of ["saveTex", "reloadTex", "compileTex", "showPDF", "openTex"]) {
    $(id).disabled = compiling || (id !== "openTex" && !tex);
  }
}
$("latex").onclick = () => toggleEditor(true);
$("hideEditor").onclick = () => toggleEditor(false);
$("openTex").onclick = () => { if (confirmDiscard()) bridge("openTex", { path: active?.path || "" }); };
$("reloadTex").onclick = () => { if (confirmDiscard()) bridge("reloadTex"); };
$("saveTex").onclick = () => bridge("saveTex", { content: $("source").value });
$("compileTex").onclick = () => bridge("compileTex", { content: $("source").value });
$("showPDF").onclick = () => bridge("showPDF");
$("source").onkeydown = (event) => {
  if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "s") {
    event.preventDefault();
    if (!$("saveTex").disabled) $("saveTex").click();
  }
};
const chatReceive = window.receive;
window.receive = (event) => {
  switch (event.kind) {
    case "texOpened":
      tex = event;
      $("texName").textContent = event.name;
      $("texName").title = event.path;
      $("source").disabled = false;
      $("source").value = savedSource = event.source;
      $("texStatus").textContent = "Arquivo carregado.";
      if (active && !active.messages.length && !active.path) {
        active.path = event.directory;
        render();
      }
      updateTexControls();
      break;
    case "texSaved":
      savedSource = $("source").value;
      break;
    case "texCompiling":
      compiling = true;
      texLines = [];
      $("texLog").textContent = "";
      $("texStatus").textContent = "Compilando…";
      updateTexControls();
      break;
    case "texLine":
      texLines.push(event.line);
      break;
    case "texDone":
      compiling = false;
      $("texLog").textContent = texLines.join("\n");
      $("texStatus").textContent = event.code === 0 ? "PDF atualizado." : (event.text || "Falha na compilação. Veja o log.");
      updateTexControls();
      break;
    case "texStatus":
      $("texStatus").textContent = event.text;
      break;
    default:
      chatReceive(event);
  }
};

bridge("load");
