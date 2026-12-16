import { Controller } from "@hotwired/stimulus";

// partitia-ui's list filters (Partitia::Ui::ListFilters): a choice or a date applies as soon as
// it changes (the form's GET, into the list's Turbo Frame); text waits for Enter. It hides the
// form's Apply button, which is there for when this controller is not running. Written into
// the app by partitia:ui:install (app/javascript/controllers/partitia_ui/): the app's to change.
//
//   <form data-controller="partitia-ui--list-filters"
//         data-action="change->partitia-ui--list-filters#submit formdata->partitia-ui--list-filters#compact">
//     ... <button type="submit" data-partitia-ui--list-filters-target="apply">Apply</button>

// Survives the frame swap that replaces the form: which field to focus again
let pendingFocus = null;

export default class extends Controller {
  static targets = ["apply"];

  connect() {
    this.applyTargets.forEach((button) => (button.hidden = true));
    if (!pendingFocus) return;
    const field = this.element.elements.namedItem(pendingFocus);
    pendingFocus = null;
    if (field && typeof field.focus === "function") field.focus();
  }

  // Leaves blank fields out of the URL (?source=website, not ?status=&source=website&owner=)
  compact(event) {
    for (const [name, value] of [...event.formData.entries()]) {
      if (value === "") event.formData.delete(name);
    }
  }

  submit(event) {
    const field = event.target;
    if (!field.matches("select, input[type=date]")) return;
    pendingFocus = field.name;
    this.element.requestSubmit();
  }
}
