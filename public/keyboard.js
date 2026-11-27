(() => {
  const textInputTypes = new Set(["", "text", "search", "url", "email", "password", "tel"]);
  const navAltKeys = new Set(["n", "p", "f", "b"]);
  let heldShortcut = null;

  // A native drag needs transferable data in Firefox; the work itself stays in Elm.
  document.addEventListener("dragstart", (event) => {
    if (
      event.target instanceof HTMLElement &&
      event.target.closest(".work-list-card, .work-block, .opp-tag-btn") &&
      event.dataTransfer
    ) {
      event.dataTransfer.setData("text/plain", "drag-item");
    }
  });

  function isTextEditor(target) {
    if (target instanceof HTMLTextAreaElement) return !target.readOnly && !target.disabled;
    if (target instanceof HTMLInputElement) {
      return !target.readOnly && !target.disabled && textInputTypes.has((target.type || "").toLowerCase());
    }
    return false;
  }

  // Authorized minimal JS for Emacs cursor editing (Ctrl+a, Ctrl+e, Ctrl+k) inside text fields.
  function handleTextEditing(event, target) {
    if (!event.ctrlKey || event.altKey || event.metaKey || event.shiftKey || event.isComposing) return false;
    const key = event.key.toLowerCase();
    if (key !== "a" && key !== "e" && key !== "k") return false;

    const value = target.value;
    const pos = target.selectionStart ?? value.length;
    const end = target.selectionEnd ?? pos;

    if (key === "a") {
      event.preventDefault();
      const lineStart = value.lastIndexOf("\n", Math.max(0, pos - 1)) + 1;
      target.setSelectionRange(lineStart, lineStart);
      return true;
    }

    if (key === "e") {
      event.preventDefault();
      const nextNewline = value.indexOf("\n", end);
      const lineEnd = nextNewline === -1 ? value.length : nextNewline;
      target.setSelectionRange(lineEnd, lineEnd);
      return true;
    }

    if (key === "k") {
      event.preventDefault();
      const nextNewline = value.indexOf("\n", pos);
      let killEnd;
      if (nextNewline === -1) {
        killEnd = value.length;
      } else if (nextNewline === pos) {
        killEnd = pos + 1;
      } else {
        killEnd = nextNewline;
      }
      if (killEnd > pos) {
        target.value = value.slice(0, pos) + value.slice(killEnd);
        target.setSelectionRange(pos, pos);
        target.dispatchEvent(new Event("input", { bubbles: true }));
      }
      return true;
    }

    return false;
  }

  // Prevent browser-reserved defaults for Emacs navigation shortcuts handled in Elm.
  document.addEventListener("keydown", (event) => {
    if (event.defaultPrevented || event.isComposing) return;

    const target = event.target;
    if (!(target instanceof HTMLElement)) return;

    if (isTextEditor(target)) {
      handleTextEditing(event, target);
      return;
    }

    if (target.isContentEditable || target.closest("input, textarea, select, form, [role='dialog']")) return;
    if (document.querySelector("[role='dialog']")) return;

    const key = event.key.toLowerCase();

    if (event.repeat && event.code === heldShortcut) {
      event.preventDefault();
      return;
    }

    // Tab / Shift+Tab toggle and collapse sections in Elm.
    if (event.key === "Tab" && !event.ctrlKey && !event.altKey && !event.metaKey) {
      event.preventDefault();
      return;
    }

    // Alt+n/p/f/b move between items and columns without opening Firefox menus.
    if (event.altKey && !event.ctrlKey && !event.metaKey && !event.shiftKey && navAltKeys.has(key)) {
      event.preventDefault();
      return;
    }

    // Ctrl+o inserts a new pending item in Elm without opening the browser's Open File dialog.
    if (event.ctrlKey && !event.altKey && !event.metaKey && !event.shiftKey && key === "o") {
      event.preventDefault();
      heldShortcut = event.code;
      return;
    }

    // Ctrl+c starts/confirms the C-c C-c completion chord only when no text is selected.
    if (event.ctrlKey && !event.altKey && !event.metaKey && !event.shiftKey && key === "c") {
      const selection = window.getSelection ? window.getSelection().toString() : "";
      if (selection === "") {
        event.preventDefault();
      }
      return;
    }

    // Keep Ctrl+r shortcut for adding a process.
    if (event.ctrlKey && !event.altKey && !event.metaKey && !event.shiftKey && key === "r") {
      const button = document.getElementById("process-shortcut");
      if (button instanceof HTMLButtonElement) {
        event.preventDefault();
        heldShortcut = event.code;
        if (!event.repeat && !button.disabled && !button.closest("[inert]")) {
          button.click();
        }
      }
    }
  });

  document.addEventListener("keyup", (event) => {
    if (event.code === heldShortcut || event.key === "Control") heldShortcut = null;
  });
  window.addEventListener("blur", () => {
    heldShortcut = null;
  });
})();
