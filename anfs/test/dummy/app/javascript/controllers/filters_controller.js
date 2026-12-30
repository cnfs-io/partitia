import { Controller } from "@hotwired/stimulus";

// A list's filters (Components::FilterSidebar): the form submits as a box is ticked (a GET, a
// Turbo visit), an empty search stays out of the URL, and the Apply button (for when this does
// not run) is hidden.
//
//   <form data-controller="filters" data-action="change->filters#submit formdata->filters#compact">
//     ... <button type="submit" data-filters-target="apply">Apply</button>
export default class extends Controller {
  static targets = ["apply"];

  connect() {
    this.applyTargets.forEach((button) => (button.hidden = true));
  }

  submit(event) {
    if (event.target.type === "checkbox") this.element.requestSubmit();
  }

  // ?state[]=draft, not ?state[]=&state[]=draft: a facet's empty value stays only when nothing of
  // it is ticked (it then means every value); an empty search goes
  compact(event) {
    const data = event.formData;
    if (data.get("q") === "") data.delete("q");
    for (const name of new Set(data.keys())) {
      const values = data.getAll(name);
      if (values.includes("") && values.some((v) => v !== "")) {
        data.delete(name);
        values.filter((v) => v !== "").forEach((v) => data.append(name, v));
      }
    }
  }
}
