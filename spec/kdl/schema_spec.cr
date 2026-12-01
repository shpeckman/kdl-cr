require "../spec_helper"

private def schema : KDL::Schema
  schema = KDL::Schema.new
  schema.node "gap", KDL::Schema.integer("pixels", min: 0, max: 100)
  schema.node "scale", KDL::Schema.float("scale", min: 0.5)
  schema.node "title", KDL::Schema.string("text", nilable: true)
  schema.node "overflow", KDL::Schema.string("mode", choices: ["accept", "tab", "scroll"])
  schema.node "exec", KDL::Schema.string("command"), repeated: true
  schema.node "mode", KDL::Schema.integer("width"), KDL::Schema.integer("height"), KDL::Schema.integer("refresh"),
    required_arguments: 2
  schema.node "outputs", rest: KDL::Schema.string("output")
  schema.node "bind", KDL::Schema.string("trigger"),
    properties: {"locked" => KDL::Schema.bool("locked"), "name" => KDL::Schema.string("name")},
    required_properties: ["name"]
  schema.node "output", KDL::Schema.string("name"), repeated: true do |output|
    output.node "enabled", KDL::Schema.bool("enabled")
  end
  schema.node "binds", open: true do |binds|
  end
  schema
end

private def problems(text : String) : Array(String)
  schema.check(KDL.parse(text)).map(&.to_s)
end

describe KDL::Schema do
  it "accepts a fitting document" do
    problems(<<-KDL).should eq [] of String
      gap 8
      scale 1
      title #null
      overflow tab
      exec "a"
      exec "b"
      mode 1920 1080
      outputs "DP-1" "HDMI-A-1"
      bind "super+h" name=left locked=#true
      output "DP-1" { enabled #false; }
      binds { anything 1 2 x=3 { more; } }
      KDL
  end

  it "reports unknown nodes with a near name" do
    problems("gpa 8\nzzzzzz 1").should eq [
      %(1:1: unknown node "gpa" (did you mean "gap"?)),
      %(2:1: unknown node "zzzzzz"),
    ]
  end

  it "reports kinds, choices and ranges at the value" do
    problems("gap \"8\"\ngap -1\nscale 0.25\noverflow tabs\ntitle 3").should eq [
      %(1:5: expected an integer for pixels, got "8"),
      %(2:1: "gap" repeats from line 1 (remove one of them)),
      %(2:5: pixels must be at least 0, got -1),
      %(3:7: scale must be at least 0.5, got 0.25),
      %(4:10: expected one of accept, tab, scroll for mode, got tabs (did you mean "tab"?)),
      %(5:7: expected a string for text, got 3),
    ]
  end

  it "reports #null where not allowed" do
    problems("gap #null").should eq [%(1:5: pixels can't be #null)]
  end

  it "reports missing and extra arguments" do
    problems("mode 1920\nmode 1 2 3 4\ngap").should eq [
      %(1:1: "mode" needs 2 arguments (add height)),
      %(2:1: "mode" repeats from line 1 (remove one of them)),
      %(2:12: "mode" takes 3 arguments (remove 4)),
      %(3:1: "gap" needs 1 argument (add pixels)),
    ]
  end

  it "reports properties at their key" do
    problems(%(bind "x" lockd=#true)).should eq [
      %(1:10: unknown property "lockd" of "bind" (did you mean "locked"?)),
      %(1:1: "bind" needs property "name" (add name=…)),
    ]
    problems(%(bind "x" name=n locked=1)).should eq [%(1:24: expected #true or #false for locked, got 1)]
  end

  it "checks children and blocks" do
    problems("output \"DP-1\" {\n    enabled 1\n    scale 2\n}\ngap 1 { x; }").should eq [
      %(2:13: expected #true or #false for enabled, got 1),
      %(3:5: unknown node "scale"),
      %(5:1: "gap" takes no children (remove the block)),
    ]
  end

  it "reports missing required nodes at the parent" do
    schema = KDL::Schema.new
    schema.node "output", repeated: true do |output|
      output.node "name", KDL::Schema.string("name"), required: true
    end
    schema.node "version", KDL::Schema.integer("version"), required: true
    schema.check(KDL.parse("output {\n}")).map(&.to_s).should eq [
      %(1:1: missing node "name" in "output" (add it)),
      %(missing node "version" (add it)),
    ]
  end

  it "checks other names with the other declaration" do
    schema = KDL::Schema.new
    schema.other = KDL::Schema::Node.new("variable", [KDL::Schema.string("value")], repeated: true)
    schema.check(KDL.parse("A x\nB 1")).map(&.to_s).should eq [%(2:3: expected a string for value, got 1)]
  end

  it "counts columns in characters after a type and on CRLF lines" do
    problems("title \"é\"\r\ngap (u8)\"x\"").should eq [%(2:5: expected an integer for pixels, got (u8)x)]
  end
end
