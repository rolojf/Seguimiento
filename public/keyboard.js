(() => {
  const addButtons = {
    a: "pending-shortcut",
    t: "pending-shortcut",
    o: "opportunity-shortcut",
    r: "process-shortcut",
  };
  let heldShortcut = null;

  // A native drag needs transferable data in Firefox; the work itself stays in Elm.
  document.addEventListener("dragstart", (event) => {
    if (event.target instanceof HTMLElement && event.target.closest(".work-list-card, .work-block") && event.dataTransfer) {
      event.dataTransfer.setData("text/plain", "deep-work");
    }
  });

  // Handle shortcuts delivered to the page; browsers can reserve Ctrl+T for a new tab.
  // Elm opens the section and keeps any draft already in progress.
  document.addEventListener("keydown", (event) => {
    if (event.defaultPrevented || !event.ctrlKey || event.altKey || event.metaKey || event.shiftKey || event.isComposing) return;

    // Holding a captured shortcut must not reload the page after the form gains focus.
    if (event.repeat && event.code === heldShortcut) {
      event.preventDefault();
      return;
    }

    const target = event.target;
    if (!(target instanceof HTMLElement) || target.isContentEditable || target.closest("input, textarea, select, form, [role='dialog']")) return;

    const buttonId = addButtons[event.key.toLowerCase()];
    if (!buttonId) return;

    const button = document.getElementById(buttonId);
    if (!(button instanceof HTMLButtonElement)) return;

    event.preventDefault();
    heldShortcut = event.code;
    if (event.repeat || button.disabled || button.closest("[inert]")) return;

    button.click();
  });

  document.addEventListener("keyup", (event) => {
    if (event.code === heldShortcut || event.key === "Control") heldShortcut = null;
  });
  window.addEventListener("blur", () => { heldShortcut = null; });
})();
