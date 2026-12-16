module Partitia
  module Dev
    module Console
      # The segments other gems add to the console prompt, after Rails' own name and env:
      #
      #   crm(dev)[acme]:001>
      #
      # partitia-dev is domain-agnostic: it knows nothing about tenancy or any other concern.
      # A contributing gem supplies a block returning the segment's text (nil or "" renders
      # nothing) and an optional named color
      # (Partitia::Dev.console { |c| c.prompt_segment(color:) { ... } }); this module renders
      # them, at every prompt, where the prompt has %P (IRBConsole puts it after the env).
      module Prompt
        module_function

        # Named colors -> ANSI SGR codes. Callers use the names; see
        # Partitia::Dev::Builder#prompt_segment.
        COLORS = {
          red: 31, green: 32, yellow: 33, blue: 34,
          magenta: 35, cyan: 36, grey: 90, gray: 90
        }.freeze

        # ANSI color. `code` may be a named color (Symbol) or a raw SGR integer. Reline
        # measures the prompt without the escapes itself, as with IRB's own colors.
        def color(code, text)
          code = COLORS.fetch(code, 0) if code.is_a?(Symbol)
          "\e[#{code}m#{text}\e[0m"
        end

        # Registry of contributed segments: { color:, body: }, in registration order.
        def segment_registry
          @segment_registry ||= []
        end

        # Append a prompt segment. `color:` is a name from COLORS (or nil for no color); the
        # block returns the segment text at render time.
        def register_segment(color: nil, &body)
          segment_registry << { color: color, body: body } if body
        end

        # One contributed segment, bracketed and colored, or "" when the body yields nothing
        # (or raises: a prompt never breaks the console).
        def render_segment(segment)
          text = begin
            segment[:body].call
          rescue StandardError
            nil
          end
          return "" if text.nil? || text.to_s.empty?

          colored = segment[:color] ? color(segment[:color], text) : text
          "[#{colored}]"
        end

        def render_segments
          segment_registry.map { |s| render_segment(s) }.join
        end

        # IRB expands its own %-escapes in the prompt; %P is ours: the segments, rendered at
        # each prompt (a % in a segment's text stays a %).
        module Format
          private

          def format_prompt(format, *rest)
            if format.include?("%P")
              format = format.gsub("%P") { Partitia::Dev::Console::Prompt.render_segments.gsub("%", "%%") }
            end
            super
          end
        end

        def install!
          require "irb"
          IRB::Irb.prepend(Format) unless IRB::Irb <= Format
        end
      end
    end
  end
end
