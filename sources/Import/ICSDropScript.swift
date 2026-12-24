import Foundation

/// Simulates dropping a file on the calendar, which opens Proton's import dialog.
///
/// Relies on Proton's markup (see `InteractiveCalendarView.tsx` and `Dropzone.tsx` in
/// https://github.com/ProtonMail/WebClients). If imports stop working after a Proton
/// update, check these selectors first.
enum ICSDropScript {
    static let host = "calendar.proton.me"

    /// Day/week view and month view.
    private static let target = "document.querySelector('.calendar-time-grid, .is-month-view')"

    /// Starts a drag and returns whether the calendar accepts it. Proton only shows its
    /// "Drop to upload" overlay when it does (e.g. not while a dialog is open).
    static let prepare = """
    const target = \(target);
    if (!target) return false;

    const dataTransfer = new DataTransfer();
    dataTransfer.items.add(new File([""], "event.ics", { type: "text/calendar" }));
    const send = (type) => target.dispatchEvent(
      new DragEvent(type, { bubbles: true, cancelable: true, dataTransfer })
    );

    send("dragenter");
    for (let i = 0; i < 10; i++) {
      await new Promise((resolve) => setTimeout(resolve, 30));
      if (document.querySelector(".main-dropzone")) return true;
    }
    send("dragleave");
    return false;
    """

    /// Finishes the drag started by `prepare`. Arguments: `name`, `base64`.
    static let drop = """
    const target = \(target);
    if (!target) return false;

    // Keep the raw bytes: Proton detects the text encoding itself.
    const bytes = Uint8Array.from(atob(base64), (char) => char.charCodeAt(0));
    const dataTransfer = new DataTransfer();
    dataTransfer.items.add(new File([bytes], name, { type: "text/calendar" }));
    target.dispatchEvent(new DragEvent("drop", { bubbles: true, cancelable: true, dataTransfer }));
    return true;
    """
}
