// An inactive, transparent fixture. No real accounts, network pages or keystrokes.
const { app, BrowserWindow, protocol } = require("electron")
const readline = require("node:readline")

app.setName("zOrbit sidebar fixture")
app.setPath("userData", process.argv[2])
app.setPath("sessionData", process.argv[2])
app.commandLine.appendSwitch("disable-background-networking")
app.commandLine.appendSwitch("force-renderer-accessibility")
protocol.registerSchemesAsPrivileged([{ scheme: "app", privileges: { standard: true, secure: true } }])
app.dock.hide()

function row(id, title, status = "", disabled = false) {
  const activity = status
    ? `<div role="status" aria-label="${status}"><span role="img" aria-label="busy"></span></div>`
    : ""
  return `<li>
    <div role="button" tabindex="0" aria-label="${title}" aria-disabled="${disabled}" id="${id}" class="group sidebar-item">
      <div role="group" tabindex="-1" aria-label="${title}">${title}</div>
      ${activity}
      <div><button aria-label="Pin chat"></button><button aria-label="Archive chat"></button></div>
    </div>
  </li>`
}

const html = `<!doctype html>
  <meta charset="utf-8">
  <meta http-equiv="Content-Security-Policy" content="default-src 'none'">
  <aside id="app-shell-sidebar"><nav aria-label="Chat history">
    <section aria-label="Projects"><h2>Pinned</h2><ul>
      ${row("project", "Build", "Working")}
      ${row("pinned", "Pinned", "Working")}
    </ul></section>
    <section aria-label="Chats"><h2 id="heading">Recents</h2><ul>
      ${row("one", "Twin")}
      ${row("job", "Build", "Working")}
      ${row("two", "Twin")}
      ${row("idle", "Working in Swift")}
      ${row("disabled", "Unavailable", "", true)}
      <li><button class="sidebar-item">Project</button></li>
    </ul></section>
  </nav></aside>
  <main><nav><h2>Recents</h2><ul>${row("outside", "Not a session", "Working")}</ul></nav></main>`

const actions = {
  check: "",
  rename: 'document.getElementById("two").setAttribute("aria-label", "Changed")',
  close: 'document.getElementById("one").remove()',
  hide: 'document.getElementById("app-shell-sidebar").hidden = true',
  chinese: `document.getElementById("heading").textContent = "最近"
    document.getElementById("idle").setAttribute("aria-label", "旅行计划")
    document.querySelectorAll("[role=status]").forEach(r => r.setAttribute("aria-label", "运行中"))`,
  done: 'document.querySelectorAll("[role=status]").forEach(r => r.remove())',
  more: `for (let i = 1; i <= 7; i++) {
    const original = document.getElementById("idle")
    const copy = original.cloneNode(true)
    copy.id = "task" + i
    copy.setAttribute("aria-label", "Task " + i)
    original.parentNode.append(copy)
  }`,
}

app.whenReady().then(async () => {
  app.setAccessibilitySupportEnabled(true)
  protocol.handle("app", () => new Response(html, { headers: { "content-type": "text/html; charset=utf-8" } }))
  const window = new BrowserWindow({
    x: -3500, y: -2600, width: 600, height: 700, show: false, opacity: 0, skipTaskbar: true,
    webPreferences: { nodeIntegration: false, contextIsolation: true, sandbox: true, backgroundThrottling: false },
  })
  window.setIgnoreMouseEvents(true)
  await window.loadURL("app://fixture/index.html")
  await window.webContents.executeJavaScript(`
    window.chosen = "none"
    document.querySelectorAll("button, [role=button]").forEach(button => {
      button.addEventListener("click", event => {
        event.stopPropagation()
        window.chosen = button.id || "unexpected"
      })
    })`)
  window.showInactive()
  // Let Chromium attach the AX actions before exposing the fixture to the test.
  await new Promise(resolve => setTimeout(resolve, 400))
  const input = readline.createInterface({ input: process.stdin })
  for await (const line of input) {
    if (!Object.hasOwn(actions, line)) throw Error("Unknown fixture command")
    const chosen = await window.webContents.executeJavaScript(actions[line] + "; window.chosen")
    process.stdout.write(chosen + "\n")
  }
  app.quit()
}).catch(error => {
  console.error(error)
  app.exit(1)
})

setTimeout(() => app.exit(1), 30000).unref()
