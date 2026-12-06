// Frontend komunikuje się z backendem przez nginx: /api/* → backend:5000
const $ = (id) => document.getElementById(id);

const EVENT_LABELS = {
  TASK_CREATED: "dodano",
  TASK_TOGGLED: "zmieniono",
  TASK_DELETED: "usunięto",
};

async function api(path, options = {}) {
  const res = await fetch("/api" + path, options);
  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
  return body;
}

function showError(message) {
  $("error").textContent = message ? "Błąd: " + message : "";
  $("error").hidden = !message;
}

function setStatus(ok) {
  $("status").textContent = ok ? "backend działa" : "backend niedostępny";
  $("status").className = "status " + (ok ? "ok" : "down");
}

function renderTasks(tasks) {
  const list = $("tasks");
  list.replaceChildren();
  for (const task of tasks) {
    const li = document.createElement("li");
    li.classList.toggle("done", task.done);

    const label = document.createElement("label");
    const checkbox = document.createElement("input");
    checkbox.type = "checkbox";
    checkbox.checked = task.done;
    checkbox.onchange = () => run(() => api(`/tasks/${task.id}`, { method: "PATCH" }));
    label.append(checkbox, task.title);

    const del = document.createElement("button");
    del.className = "delete";
    del.title = "Usuń";
    del.textContent = "×";
    del.onclick = () => run(() => api(`/tasks/${task.id}`, { method: "DELETE" }));

    li.append(label, del);
    list.append(li);
  }
  const done = tasks.filter((t) => t.done).length;
  $("summary").textContent = tasks.length
    ? `Zadania: ${tasks.length}, ukończone: ${done}`
    : "Brak zadań – dodaj pierwsze.";
}

function renderEvents(events) {
  const list = $("events");
  list.replaceChildren();
  if (!events.length) {
    list.innerHTML = '<li class="muted">Brak zdarzeń.</li>';
    return;
  }
  for (const e of events) {
    const li = document.createElement("li");
    const time = document.createElement("time");
    // baza zapisuje czas w UTC – pokazujemy czas lokalny
    time.textContent = new Date(e.created_at + "Z").toLocaleTimeString("pl-PL");
    const badge = document.createElement("span");
    badge.className = "badge " + e.event_type;
    badge.textContent = EVENT_LABELS[e.event_type] || e.event_type;
    const detail = document.createElement("span");
    detail.className = "detail";
    detail.textContent = `zadanie #${e.task_id}` + (e.payload ? ` – ${e.payload}` : "");
    li.append(time, badge, detail);
    list.append(li);
  }
}

async function loadTasks() {
  try {
    renderTasks(await api("/tasks"));
    setStatus(true);
  } catch (err) {
    setStatus(false);
    showError(err.message);
  }
}

async function loadEvents() {
  try {
    renderEvents(await api("/events"));
  } catch {
    /* status pokazuje loadTasks */
  }
}

// wykonaj akcję, odśwież listę; zdarzenie dociera z opóźnieniem (asynchronicznie przez Kafkę)
async function run(action) {
  showError("");
  try {
    await action();
  } catch (err) {
    showError(err.message);
  }
  await loadTasks();
  setTimeout(loadEvents, 1000);
}

$("form").onsubmit = async (ev) => {
  ev.preventDefault();
  const input = $("title");
  const button = ev.target.querySelector("button");
  const title = input.value.trim();
  if (!title) return;
  button.disabled = true;
  await run(() =>
    api("/tasks", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ title }),
    })
  );
  input.value = "";
  button.disabled = false;
  input.focus();
};

loadTasks();
loadEvents();
setInterval(loadEvents, 5000);
