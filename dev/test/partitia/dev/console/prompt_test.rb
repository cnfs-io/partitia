require "test_helper"

class Partitia::Dev::Console::PromptTest < ActiveSupport::TestCase
  Prompt = Partitia::Dev::Console::Prompt

  test ".color wraps named colors in ANSI escapes" do
    assert_equal "\e[34mx\e[0m", Prompt.color(:blue, "x")
  end

  test ".color accepts raw SGR integers and falls back to 0 for unknown names" do
    assert_equal "\e[90mx\e[0m", Prompt.color(90, "x")
    assert_equal "\e[0mx\e[0m", Prompt.color(:mauve, "x")
  end

  test ".color treats grey and gray alike" do
    assert_equal Prompt.color(:gray, "x"), Prompt.color(:grey, "x")
  end

  test ".render_segment renders nothing for nil or empty text" do
    assert_equal "", Prompt.render_segment({ color: :red, body: -> { nil } })
    assert_equal "", Prompt.render_segment({ color: :red, body: -> { "" } })
  end

  test ".render_segment brackets uncolored text" do
    assert_equal "[acme]", Prompt.render_segment({ color: nil, body: -> { :acme } })
  end

  test ".render_segment brackets colored text" do
    assert_equal "[#{Prompt.color(:blue, "acme")}]", Prompt.render_segment({ color: :blue, body: -> { "acme" } })
  end

  test ".register_segment ignores registrations without a block" do
    Prompt.register_segment(color: :red)

    assert_empty Prompt.segment_registry
  end

  test ".render_segments renders the contributed segments in order, nothing for an empty or failing one" do
    Prompt.register_segment(color: :blue) { "acme" }
    Prompt.register_segment { nil }
    Prompt.register_segment { raise "no tenant" }
    Prompt.register_segment { "x" }

    assert_equal "[#{Prompt.color(:blue, "acme")}][x]", Prompt.render_segments
  end
end
