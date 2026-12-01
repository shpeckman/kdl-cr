require "../spec_helper"

describe "KDL locations" do
  it "records where nodes, arguments and properties start" do
    document = KDL.parse("a 1\n  (t)b x=\"y\" {\n    c #true\n  }")
    a, b = document.nodes
    a.location.should eq KDL::Location.new(1, 1)
    a.arguments[0].location.should eq KDL::Location.new(1, 3)
    b.location.should eq KDL::Location.new(2, 3)
    b.property_locations["x"].should eq KDL::Location.new(2, 8)
    b.properties["x"].location.should eq KDL::Location.new(2, 10)
    b.children[0].location.should eq KDL::Location.new(3, 5)
    b.children[0].arguments[0].location.should eq KDL::Location.new(3, 7)
  end

  it "counts a lone carriage return as a newline" do
    KDL.parse("a\rb")[1].location.should eq KDL::Location.new(2, 1)
  end

  it "leaves built nodes without a location" do
    KDL::Node.new("a").location.should be_nil
    KDL::Value.new(1).location.should be_nil
  end

  it "doesn't compare locations" do
    KDL.parse("a 1").should eq KDL.parse("\n\n   a    1")
  end
end

describe KDL::ParseError do
  it "gives the reason and place of the mistake" do
    error = expect_raises(KDL::ParseError) { KDL.parse("a {\n  b") }
    error.reason.should eq "Expected RBRACE, got EOF"
    error.location.should eq KDL::Location.new(2, 4)
    error.message.should eq "Expected RBRACE, got EOF (2:4)"
  end

  it "rejects escapes of surrogate code points" do
    error = expect_raises(KDL::Tokenizer::Error) { KDL.parse(%(a "\\u{d800}")) }
    error.reason.should eq "Invalid code point 55296"
  end

  it "rejects a signed identifier with a dot before a digit" do
    %w(-.5 +.5 .5).each do |text|
      error = expect_raises(KDL::ParseError) { KDL.parse("n #{text}") }
      error.reason.should eq "Identifier cannot look like an illegal float"
    end
  end
end

describe KDL::Value do
  it "quotes strings that would read back as another value" do
    %w(true false null inf -inf nan -1 +1 1a .5 -.5 +.5).each do |text|
      KDL::Value.new(text).to_s.should eq text.inspect
      KDL.parse("n #{KDL::Value.new(text)}").nodes[0].arguments[0].value.should eq text
    end
  end

  it "leaves other identifiers bare" do
    %w(a-1 - --x -a .a +x).each do |text|
      KDL::Value.new(text).to_s.should eq text
      KDL.parse("n #{text}").nodes[0].arguments[0].value.should eq text
    end
  end

  it "reads any integer as Int64" do
    KDL::Value.new(3).as_i64?.should eq 3_i64
  end

  it "matches Crystal values in case" do
    ("x" === KDL::Value.new("x")).should be_true
    (/a/ === KDL::Value.new("cat")).should be_true
  end
end
