import { DOMParser } from "prosemirror-model";
import { EditorState } from "prosemirror-state";
import { EditorView } from "prosemirror-view";
import { schema } from "prosemirror-schema-basic";
import { history, undo } from "prosemirror-history";
import { keymap } from "prosemirror-keymap";

window.startProseMirror = (host, initial, onEdit) => {
  const template = document.createElement("div");
  template.innerHTML = initial;
  const view = new EditorView(host, {state: EditorState.create({
    schema, doc: DOMParser.fromSchema(schema).parse(template),
    plugins: [history(), keymap({"Mod-z": undo})]
  }), dispatchTransaction(tr) {
    view.updateState(view.state.apply(tr));
    if (tr.docChanged) onEdit();
  }});
  return {field: view.dom, read: () => view.state.doc.textContent};
};

import {basicSetup} from "codemirror";
import {EditorView as CodeMirror} from "@codemirror/view";
window.startCodeMirror = (parent, doc, onEdit) => {
  const view = new CodeMirror({parent, doc, extensions:[basicSetup, CodeMirror.updateListener.of(update => {
    if (update.docChanged) onEdit();
  })]});
  return {field:view.contentDOM, read:() => view.state.doc.toString(), select:(from, to) => {
    view.focus(); view.dispatch({selection:{anchor:from,head:to}});
  }};
};

import {createElement, useState} from "react";
import {createRoot} from "react-dom/client";
import {flushSync} from "react-dom";
window.startControlledInput = (host, initial, onEdit) => {
  let model = initial;
  function ControlledInput() {
    const [value, setValue] = useState(initial);
    return createElement("textarea", {value, onChange: event => {
      model = event.target.value; setValue(model); onEdit();
    }});
  }
  flushSync(() => createRoot(host).render(createElement(ControlledInput)));
  return {field:host.querySelector("textarea"), read:() => model};
};
