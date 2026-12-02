// Synthetic documents on loopback. The native driver interacts through the packaged app's UI.
(async () => {
  const q = new URLSearchParams(location.search);
  const kind = q.get("kind"), token = q.get("token"), depth = Number(q.get("depth") || 0);
  const caret = kind.endsWith("-caret");
  const phrase = caret ? "\u{AE08}\u{C694}\u{C77C}\u{AE4C}\u{C9C0} \u{CD08}\u{C548} \u{ACF5}\u{C720}\u{D574} \u{C8FC}\u{C2E4} \u{C218} \u{C788}\u{C744}\u{AE4C}\u{C694}?" : "I just wanted to ask if you could share the draft.";
  const answer = caret ? "Could you share the draft by Friday?" : "Could you share the draft?";
  const before = "Before. ", after = " After.";
  const original = before + phrase + after, expected = before + answer + after;
  const paragraphs = kind === "iframe-caret" || kind === "iframe-paragraph" || kind === "tinymce-paragraph";
  const paragraphMarkup = "<p><i>Before.</i></p><p>" + phrase + "</p><p><i>After.</i></p>";
  const paragraphText = el => [...el.querySelectorAll("p")].map(p => p.textContent).join(" ");
  const markup = '<p><i>Before.</i> <strong>' + phrase + '</strong> <i>After.</i></p>';
  const host = document.querySelector("#host"), neighbor = document.querySelector("#neighbor");
  neighbor.textContent = original;
  function report(state) {
    if (parent === window) document.title = token + " " + state;
    else parent.postMessage({token, state}, "*");
  }
  let sendSelect;
  if (parent === window) {
    const select = document.createElement("button");
    select.textContent = "Select sample";
    select.setAttribute("contenteditable","false");
    select.style.cssText = "position:fixed;right:8px;top:8px;z-index:99999";
    select.onclick = () => sendSelect?.();
    document.documentElement.append(select);
  }
  window.addEventListener("error", () => report("SCRIPT_ERROR"));
  window.addEventListener("keydown", event => {
    if (event.ctrlKey && event.altKey && event.code === "Digit2" && sendSelect) {
      event.preventDefault(); event.stopImmediatePropagation();
      sendSelect();
    }
  }, true);
  if (kind === "frame-switch" && depth === 0) {
    const frames = [document.createElement("iframe"), document.createElement("iframe")];
    const ready = new Set();
    let switched = false, changed = false;
    window.addEventListener("message", e => {
      const i = frames.findIndex(f => e.source === f.contentWindow);
      if (i < 0 || e.origin !== location.origin || e.data.token !== token) return;
      if (e.data.switchFrame) {
        switched = true;
        frames[1].contentWindow.focus();
        frames[1].contentWindow.postMessage({token,select:true}, location.origin);
      } else if (e.data.state === "READY") {
        ready.add(i);
        if (ready.size === 2) report("READY");
      } else {
        if (!["SELECTED","READY"].includes(e.data.state)) changed = true;
        report(changed ? "UNEXPECTED_EDIT" : switched && i === 1 ? "SECOND_SELECTED" : e.data.state);
      }
    });
    for (const f of frames) {
      const url = new URL(location.href); url.searchParams.set("depth","1");
      f.src = url.href; host.append(f);
    }
    sendSelect = () => frames[0].contentWindow.postMessage({token,select:true}, location.origin);
    return;
  }
  const framed = ["iframe-body", "iframe-caret", "iframe-paragraph", "iframe-cross", "iframe-nested", "designMode"].includes(kind);
  const levels = kind === "iframe-nested" ? 2 : framed ? 1 : 0;
  if (depth < levels) {
    const frame = document.createElement("iframe");
    const url = new URL(location.href);
    if (kind === "iframe-cross") url.hostname = "localhost";
    url.searchParams.set("depth", String(depth + 1));
    window.addEventListener("message", e => {
      if (e.source === frame.contentWindow && e.origin === url.origin && e.data.token === token) {
        report(neighbor.textContent === original ? e.data.state : "WRONG_OWNER");
      }
    });
    frame.src = url.href; host.append(frame);
    sendSelect = () => frame.contentWindow.postMessage({token, select:true}, url.origin);
    window.addEventListener("message", e => { if (e.source === parent && e.data.token === token && e.data.select) sendSelect(); });
    return;
  }
  let field, read, editorSelect, doc = document, edits = 0;
  let notifyEdit = () => {};

  const load = url => new Promise((resolve,reject) => {
    const script = document.createElement("script"); script.src = url;
    script.onload = resolve; script.onerror = reject; document.head.append(script);
  });
  if (kind === "tinymce" || kind === "tinymce-paragraph") {
    await load("node_modules/tinymce/tinymce.min.js");
    const t = document.createElement("textarea"); host.append(t);
    const [editor] = await tinymce.init({target:t, license_key:"gpl", promotion:false, menubar:false,
      toolbar:false, statusbar:false, height:260, base_url:"/node_modules/tinymce", suffix:".min"});
    editor.setContent(paragraphs ? paragraphMarkup : markup); editor.undoManager.clear(); editor.undoManager.add();
    editor.on("input change undo redo", () => notifyEdit());
    doc = editor.getDoc(); field = editor.getBody(); read = () => paragraphs ? paragraphText(new DOMParser().parseFromString(editor.getContent(), "text/html")) :
      editor.getContent({format:"text"}).trim();
    editorSelect = () => {
      editor.focus();
      const node = (paragraphs ? field.querySelectorAll("p")[1] : field.querySelector("strong")).firstChild;
      const range = doc.createRange(); range.selectNodeContents(node);
      editor.selection.setRng(range);
    };
  } else if (kind === "react") {
    await load("models.bundle.js");
    ({field, read} = startControlledInput(host, original, () => notifyEdit()));
  } else if (kind === "quill") {
    await load("node_modules/quill/dist/quill.js");
    const editor = new Quill(host, {modules:{toolbar:false}});
    editor.clipboard.dangerouslyPasteHTML(markup);
    editor.history.clear();
    field = editor.root; read = () => editor.getText().replace(/\n$/, "");
    editorSelect = (from,to) => editor.setSelection(from,to-from);
    editor.on("text-change", () => notifyEdit());
  } else if (kind === "codemirror") {
    await load("models.bundle.js");
    ({field, read, select:editorSelect} = startCodeMirror(host, original, () => notifyEdit()));
  } else if (kind === "prosemirror") {
    await load("models.bundle.js");
    ({field, read} = startProseMirror(host, markup, () => notifyEdit()));
  } else if (framed || kind === "frame-switch" || kind === "body") {
    neighbor.remove(); document.body.innerHTML = paragraphs ? paragraphMarkup : markup;
    if (paragraphs) read = () => paragraphText(document.body);
    if (kind === "designMode") document.designMode = "on"; else document.body.contentEditable = "true";
    field = document.body;
  } else if (["input","textarea","textarea-caret","readonly","password"].includes(kind)) {
    field = document.createElement(kind.startsWith("textarea") ? "textarea" : "input");
    if (kind === "password") field.type = "password";
    field.readOnly = kind === "readonly"; field.value = original; host.append(field);
    read = () => field.value;
  } else if (kind === "canvas") {
    field = document.createElement("canvas"); field.tabIndex = 0; host.append(field);
    field.getContext("2d").fillText(original, 5, 20);
    const ctx = typeof EditContext === "function" ? new EditContext({text:original}) : null;
    if (ctx) field.editContext = ctx;
    field.addEventListener("copy", event => {
      event.preventDefault();
      event.clipboardData.setData("text/plain", phrase);
    });
    field.onclick = () => {
      field.focus();
      ctx?.updateSelection(before.length,before.length+phrase.length);
      report(ctx ? "SELECTED" : "CANVAS_ONLY");
    };
    sendSelect = field.onclick; report("READY"); return;
  } else {
    let parentNode = host;
    if (kind.startsWith("shadow-")) {
      const shell = document.createElement("div"); host.append(shell);
      parentNode = shell.attachShadow({mode:kind.slice(7)});
    }
    field = document.createElement("div"); parentNode.append(field);
    field.contentEditable = ["article","aria-static","aria-readonly"].includes(kind) ? "false" : kind === "plaintext" ? "plaintext-only" : "true";
    field.tabIndex = 0;
    if (kind.startsWith("shadow-")) field.style.cssText = "display:block;min-height:180px;padding:8px";
    if (["aria","aria-static","aria-readonly"].includes(kind)) { field.setAttribute("role","textbox"); field.setAttribute("aria-multiline","true"); }
    if (kind === "aria-readonly") field.setAttribute("aria-readonly","true");
    if (kind === "island") {
      field.innerHTML = '<span contenteditable="false" tabindex="0">' + original + '</span>';
      field = field.firstChild;
    } else { field.innerHTML = markup; }
  }
  read ??= () => field.textContent.trimEnd();
  sendSelect = () => {
    field.focus();
    if (editorSelect) editorSelect(before.length, before.length+phrase.length);
    else if (field.setSelectionRange) field.setSelectionRange(before.length, before.length + (caret ? 0 : phrase.length));
    else {
      const walker = doc.createTreeWalker(field, NodeFilter.SHOW_TEXT);
      let node;
      while ((node = walker.nextNode())) {
        const i = node.textContent.indexOf(phrase);
        if (i < 0) continue;
        const range = doc.createRange(); range.setStart(node,i); range.setEnd(node,i+(caret ? 0 : phrase.length));
        const sel = field.getRootNode().getSelection?.() ?? doc.getSelection();
        sel.setBaseAndExtent(range.startContainer,range.startOffset,range.endContainer,range.endOffset); break;
      }
    }
    report(read() === original ? "SELECTED" : "BAD_SELECTION");
  };
  window.addEventListener("message", e => { if (e.source === parent && e.data.token === token && e.data.select) sendSelect(); });
  doc.addEventListener("mouseup", event => { if (field.contains(event.target)) setTimeout(sendSelect, 0); });
  doc.addEventListener("keydown", event => {
    if (kind === "frame-switch" && event.ctrlKey && event.altKey && event.code === "Digit3") {
      event.preventDefault(); parent.postMessage({token,switchFrame:true},location.origin);
    }
    if (doc !== document && event.ctrlKey && event.altKey && event.code === "Digit2") { event.preventDefault(); event.stopImmediatePropagation(); sendSelect(); }
  }, true);
  const formattedNeighbors = [...field.querySelectorAll("i,em")].map(el => el.textContent).join("|");
  notifyEdit = () => setTimeout(() => {
    const value = read();
    const safe = neighbor.textContent === original &&
      [...field.querySelectorAll("i,em")].map(el => el.textContent).join("|") === formattedNeighbors;
    if (!safe) report(neighbor.textContent !== original ? "WRONG_OWNER" : "WRONG_FORMAT");
    else if (value === expected) { edits++; report("EDITED"); }
    else if (value.replaceAll("\u00a0", " ") === expected) { edits++; report("EDITED_NBSP"); }
    else if (value === original) { if (edits) report("UNDONE"); }
    else report("UNEXPECTED_EDIT");
  }, 40);
  doc.addEventListener("input", notifyEdit, true);
  report("READY");
})().catch(() => { document.title += " FIXTURE_ERROR"; });
