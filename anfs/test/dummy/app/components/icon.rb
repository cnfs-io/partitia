# The app's icons, as inline SVG: Lucide's outlines (ISC), 24x24, stroke currentColor, the size
# from class (size-4 by default). The names the rail, the status language and the pages use; an
# unknown name falls back to partitia-ui's Icon (and to nothing).
class Components::Icon < Components::Base
  CIRCLE = "M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0".freeze
  PATHS = {
    "home" => [ "M3 10.5 12 3l9 7.5", "M5 9.5V20a1 1 0 0 0 1 1h4v-6h4v6h4a1 1 0 0 0 1-1V9.5" ],
    "spaces" => [ "M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2z" ],
    "items" => [ "M9 11l3 3 8-8", "M20 12v7a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h9" ],
    "inbox" => [ "M22 12h-6l-2 3h-4l-2-3H2",
                 "M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z" ],
    "help-circle" => [ CIRCLE, "M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3", "M12 17h.01" ],
    "docs" => [ "M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7z", "M14 2v4a2 2 0 0 0 2 2h4", "M16 13H8", "M16 17H8", "M10 9H8" ],
    "scale" => [ "m16 16 3-8 3 8c-.87.65-1.92 1-3 1s-2.13-.35-3-1Z", "m2 16 3-8 3 8c-.87.65-1.92 1-3 1s-2.13-.35-3-1Z",
                 "M7 21h10", "M12 3v18", "M3 7h2c2 0 5-1 7-2 2 1 5 2 7 2h2" ],
    "reports" => [ "M3 3v16a2 2 0 0 0 2 2h16", "M18 17V9", "M13 17V5", "M8 17v-3" ],
    "help" => [ "M12 7v14", "M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3z" ],
    "layers" => [ "M12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83z",
                  "m22 17.65-9.17 4.16a2 2 0 0 1-1.66 0L2 17.65", "m22 12.65-9.17 4.16a2 2 0 0 1-1.66 0L2 12.65" ],
    "building" => [ "M6 22V4a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v18Z", "M6 12H4a2 2 0 0 0-2 2v6a2 2 0 0 0 2 2h2",
                    "M18 9h2a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-2", "M10 6h4", "M10 10h4", "M10 14h4", "M10 18h4" ],
    "chevrons-up-down" => [ "m7 15 5 5 5-5", "m7 9 5-5 5 5" ],
    "chevron-right" => [ "m9 18 6-6-6-6" ],
    "check" => [ "M20 6 9 17l-5-5" ],
    "plus" => [ "M5 12h14", "M12 5v14" ],
    "search" => [ "M3 11a8 8 0 1 0 16 0 8 8 0 1 0-16 0", "m21 21-4.3-4.3" ],
    "filter" => [ "M21 4h-7", "M10 4H3", "M21 12h-9", "M8 12H3", "M21 20h-5", "M12 20H3", "M14 2v4", "M8 10v4", "M16 18v4" ],
    "arrow-up" => [ "m5 12 7-7 7 7", "M12 19V5" ],
    "arrow-down" => [ "M12 5v14", "m19 12-7 7-7-7" ],
    "sort" => [ "m21 16-4 4-4-4", "M17 20V4", "m3 8 4-4 4 4", "M7 4v16" ],
    "alert" => [ "m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3", "M12 9v4", "M12 17h.01" ],
    "unplug" => [ "m19 5 3-3", "m2 22 3-3", "M6.3 20.3a2.4 2.4 0 0 0 3.4 0L12 18l-6-6-2.3 2.3a2.4 2.4 0 0 0 0 3.4Z",
                  "M7.5 13.5 10 11", "M10.5 16.5 13 14", "m12 6 6 6 2.3-2.3a2.4 2.4 0 0 0 0-3.4l-2.6-2.6a2.4 2.4 0 0 0-3.4 0Z" ],
    "lock" => [ "M5 11h14a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2z", "M7 11V7a5 5 0 0 1 10 0v4" ],
    "file-question" => [ "M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7z", "M14 2v4a2 2 0 0 0 2 2h4",
                         "M10 10.3c.2-.4.5-.8.9-1a2.1 2.1 0 0 1 2.6.4c.3.4.5.8.5 1.3 0 1.3-2 2-2 2", "M12 17h.01" ],
    "circle" => [ CIRCLE ],
    "circle-dashed" => [ "M10.1 2.18a9.93 9.93 0 0 1 3.8 0", "M17.6 3.71a9.95 9.95 0 0 1 2.69 2.7", "M21.82 10.1a9.93 9.93 0 0 1 0 3.8",
                         "M20.29 17.6a9.95 9.95 0 0 1-2.7 2.69", "M13.9 21.82a9.94 9.94 0 0 1-3.8 0", "M6.4 20.29a9.95 9.95 0 0 1-2.69-2.7",
                         "M2.18 13.9a9.93 9.93 0 0 1 0-3.8", "M3.71 6.4a9.95 9.95 0 0 1 2.7-2.69" ],
    "circle-check" => [ CIRCLE, "m9 12 2 2 4-4" ],
    "circle-x" => [ CIRCLE, "m15 9-6 6", "m9 9 6 6" ],
    "circle-minus" => [ CIRCLE, "M8 12h8" ],
    "circle-half" => [ CIRCLE, "M12 2a10 10 0 0 1 0 20z" ],
    "message" => [ "M7.9 20A9 9 0 1 0 4 16.1L2 22Z" ],
    "user" => [ "M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2", "M12 3a4 4 0 1 0 0 8a4 4 0 1 0 0-8" ],
    "calendar" => [ "M8 2v4", "M16 2v4", "M3 6a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z", "M3 10h18" ],
    "branch" => [ "M6 3v12", "M18 9a3 3 0 1 0 0-6 3 3 0 0 0 0 6z", "M6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6z", "M18 9a9 9 0 0 1-9 9" ],
    "sun" => [ "M8 12a4 4 0 1 0 8 0 4 4 0 1 0-8 0", "M12 2v2", "M12 20v2", "m4.93 4.93 1.41 1.41", "m17.66 17.66 1.41 1.41",
               "M2 12h2", "M20 12h2", "m6.34 17.66-1.41 1.41", "m19.07 4.93-1.41 1.41" ],
    "moon" => [ "M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z" ],
    "terminal" => [ "m4 17 6-6-6-6", "M12 19h8" ]
  }.freeze

  def initialize(name, class: "size-4", filled: false)
    @name = name.to_s
    @class = binding.local_variable_get(:class)
    @filled = filled
  end

  def view_template
    paths = PATHS[@name]
    return render(Partitia::Ui::Icon.new(@name)) unless paths

    svg(xmlns: "http://www.w3.org/2000/svg", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2",
        stroke_linecap: "round", stroke_linejoin: "round", aria_hidden: "true", class: [ "shrink-0", @class ]) do |s|
      paths.each_with_index do |d, i|
        # circle-half: its right half filled
        s.path(d:, fill: (@name == "circle-half" && i == 1 ? "currentColor" : nil))
      end
    end
  end
end
