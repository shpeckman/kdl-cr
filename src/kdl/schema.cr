require "levenshtein"
require "./error"
require "./document"

module KDL
  # Declares the nodes a document may hold, with their arguments,
  # properties and children, and checks documents against the declaration.
  #
  # A schema is plain data, so a program can build it from its own
  # registries at run time.
  #
  # ```
  # schema = KDL::Schema.new
  # schema.node "gap", KDL::Schema.integer("pixels", min: 0)
  # schema.node "output", KDL::Schema.string("name"), repeated: true do |output|
  #   output.node "scale", KDL::Schema.float("scale", min: 0.1)
  # end
  # schema.check(KDL.parse("gap -1")).map(&.to_s) # => ["1:5: pixels must be at least 0, got -1"]
  # ```
  class Schema
    # The kind of a value.
    enum Kind
      # Any value.
      Any
      String
      # An integer.
      Integer
      # A number: an integer or a decimal.
      Float
      Bool
    end

    # The declaration of an argument or property value.
    struct Value
      # Returns the name messages use for the value, such as `pixels`.
      getter name : ::String
      getter kind : Kind
      # Returns the strings a `Kind::String` value may be; empty allows any.
      getter choices : Array(::String)
      # Returns the smallest number allowed, or nil.
      getter min : Float64?
      # Returns the largest number allowed, or nil.
      getter max : Float64?
      # Returns whether `#null` is allowed.
      getter? nilable : Bool
      getter doc : ::String

      def initialize(@name : ::String, @kind : Kind = Kind::Any, *, @choices : Array(::String) = [] of ::String,
                     min : Number? = nil, max : Number? = nil, @nilable : Bool = false, @doc : ::String = "")
        @min = min.try(&.to_f)
        @max = max.try(&.to_f)
      end

      # Returns the problem with *value*, or nil when it fits.
      def check(value : ::KDL::Value) : Problem?
        raw = value.value
        return if raw.nil? && @nilable
        return problem(value, "#{@name} can't be #null", nil) if raw.nil?
        case @kind
        in .any?
        in .string?
          return problem(value, "expected a string for #{@name}, got #{value}", nil) unless raw.is_a?(::String)
          unless @choices.empty? || @choices.includes?(raw)
            hint = Schema.suggest(raw, @choices).try { |name| "did you mean #{name.inspect}?" }
            return problem(value, "expected one of #{@choices.join(", ")} for #{@name}, got #{value}", hint)
          end
        in .integer?
          return problem(value, "expected an integer for #{@name}, got #{value}", nil) unless raw.is_a?(Int)
          return range(value, raw)
        in .float?
          return problem(value, "expected a number for #{@name}, got #{value}", nil) unless raw.is_a?(Number)
          return range(value, raw)
        in .bool?
          return problem(value, "expected #true or #false for #{@name}, got #{value}", nil) unless raw.is_a?(Bool)
        end
      end

      private def range(value : ::KDL::Value, number : Number) : Problem?
        if (min = @min) && number < min
          problem(value, "#{@name} must be at least #{bound(min)}, got #{value}", nil)
        elsif (max = @max) && number > max
          problem(value, "#{@name} must be at most #{bound(max)}, got #{value}", nil)
        end
      end

      private def bound(number : Float64) : ::String
        number == number.round ? number.to_i64.to_s : number.to_s
      end

      private def problem(value : ::KDL::Value, message : ::String, hint : ::String?) : Problem
        Problem.new(message, hint, value.location)
      end
    end

    # The declaration of a node.
    class Node
      getter name : ::String
      # Returns the positional arguments, in order.
      getter arguments : Array(Value)
      # Returns how many of `#arguments` the node must have.
      getter required_arguments : Int32
      # Returns the declaration of arguments after `#arguments`, or nil when
      # there are none.
      getter rest : Value?
      # Returns the properties, by name.
      getter properties : Hash(::String, Value)
      # Returns the names of the properties the node must have.
      getter required_properties : Array(::String)
      # Returns the declaration of the children, or nil when the node takes
      # none.
      getter children : Schema?
      # Returns whether the node may appear more than once among its
      # siblings.
      getter? repeated : Bool
      # Returns whether the node must appear.
      getter? required : Bool
      getter doc : ::String

      def initialize(@name : ::String, @arguments : Array(Value) = [] of Value, *,
                     required_arguments : Int32? = nil, @rest : Value? = nil,
                     @properties : Hash(::String, Value) = {} of ::String => Value,
                     @required_properties : Array(::String) = [] of ::String, @children : Schema? = nil,
                     @repeated : Bool = false, @required : Bool = false, @doc : ::String = "")
        @required_arguments = required_arguments || @arguments.size
      end

      # Returns the problems of *node*, which this declaration describes, and
      # of its children.
      def check(node : ::KDL::Node) : Array(Problem)
        problems = [] of Problem
        check(node, problems)
        problems
      end

      protected def check(node : ::KDL::Node, problems : Array(Problem)) : Nil
        check_arguments(node, problems)
        check_properties(node, problems)
        if children = @children
          children.check(node.children.nodes, node, problems)
        elsif node.children?
          problems << Problem.new("#{node.name.inspect} takes no children", "remove the block", node.location)
        end
      end

      private def check_arguments(node : ::KDL::Node, problems : Array(Problem)) : Nil
        node.arguments.each_with_index do |value, index|
          if declaration = @arguments[index]? || @rest
            declaration.check(value).try { |problem| problems << problem }
          else
            problems << Problem.new("#{node.name.inspect} takes #{count(@arguments.size)}", "remove #{value}", value.location)
          end
        end
        if node.arguments.size < @required_arguments
          missing = @arguments[node.arguments.size...@required_arguments].join(", ", &.name)
          problems << Problem.new("#{node.name.inspect} needs #{count(@required_arguments)}", "add #{missing}", node.location)
        end
      end

      private def check_properties(node : ::KDL::Node, problems : Array(Problem)) : Nil
        node.properties.each do |key, value|
          if declaration = @properties[key]?
            declaration.check(value).try { |problem| problems << problem }
          else
            hint = Schema.suggest(key, @properties.keys).try { |name| "did you mean #{name.inspect}?" }
            location = node.property_locations[key]? || value.location
            problems << Problem.new("unknown property #{key.inspect} of #{node.name.inspect}", hint, location)
          end
        end
        @required_properties.each do |key|
          next if node.properties.has_key?(key)
          problems << Problem.new("#{node.name.inspect} needs property #{key.inspect}", "add #{key}=…", node.location)
        end
      end

      private def count(number : Int32) : ::String
        number == 1 ? "1 argument" : "#{number} arguments"
      end
    end

    # A mistake `#check` found: what is wrong, a hint how to fix it, and
    # where.
    record Problem, message : ::String, hint : ::String?, location : Location? do
      # Writes the problem as `line:column: message (hint)`; without a
      # place or hint, that part is left out.
      def to_s(io : IO) : Nil
        location.try { |place| io << place << ": " }
        io << message
        hint.try { |text| io << " (" << text << ')' }
      end
    end

    # Returns the declared nodes, by name.
    getter nodes : Hash(::String, Node) = {} of ::String => Node
    # Returns the declaration of nodes with any other name, or nil when
    # other names are mistakes.
    getter other : Node?
    # Returns whether nodes without a declaration are allowed unchecked.
    getter? open : Bool

    # Creates an empty schema. An *open* schema allows nodes it doesn't
    # declare, unchecked.
    def initialize(*, @open : Bool = false)
    end

    # Declares the node *name* with the positional *arguments*, and returns
    # the declaration.
    #
    # *required_arguments* is how many of *arguments* the node must have,
    # all by default; *rest* declares any further arguments. A node without
    # a block takes no children.
    def node(name : ::String, *arguments, required_arguments : Int32? = nil, rest : Value? = nil,
             properties : Hash(::String, Value) = {} of ::String => Value,
             required_properties : Array(::String) = [] of ::String, repeated : Bool = false,
             required : Bool = false, doc : ::String = "") : Node
      add Node.new(name, values(arguments), required_arguments: required_arguments, rest: rest,
        properties: properties, required_properties: required_properties, repeated: repeated,
        required: required, doc: doc)
    end

    # Declares the node *name* as `#node` does; the block declares its
    # children in the given schema.
    def node(name : ::String, *arguments, required_arguments : Int32? = nil, rest : Value? = nil,
             properties : Hash(::String, Value) = {} of ::String => Value,
             required_properties : Array(::String) = [] of ::String, repeated : Bool = false,
             required : Bool = false, open : Bool = false, doc : ::String = "", & : Schema ->) : Node
      children = Schema.new(open: open)
      yield children
      add Node.new(name, values(arguments), required_arguments: required_arguments, rest: rest,
        properties: properties, required_properties: required_properties, children: children,
        repeated: repeated, required: required, doc: doc)
    end

    # Adds the declaration *node*, which replaces one of the same name, and
    # returns it.
    def add(node : Node) : Node
      @nodes[node.name] = node
    end

    # Sets the declaration of nodes with names `#nodes` doesn't hold; its
    # `Node#name` is used in messages only. Returns *node*.
    def other=(node : Node) : Node
      @other = node
    end

    # Returns the problems of *document*, in document order; empty when it
    # fits the schema.
    def check(document : Document) : Array(Problem)
      problems = [] of Problem
      check(document.nodes, nil, problems)
      problems
    end

    protected def check(nodes : Array(::KDL::Node), parent : ::KDL::Node?, problems : Array(Problem)) : Nil
      seen = {} of ::String => ::KDL::Node
      nodes.each do |node|
        declaration = @nodes[node.name]? || @other
        unless declaration
          next if @open
          hint = Schema.suggest(node.name, @nodes.keys).try { |name| "did you mean #{name.inspect}?" }
          problems << Problem.new("unknown node #{node.name.inspect}", hint, node.location)
          next
        end
        if !declaration.repeated? && (first = seen[node.name]?)
          place = first.location.try { |location| " from line #{location.line}" }
          problems << Problem.new("#{node.name.inspect} repeats#{place}", "remove one of them", node.location)
        end
        seen[node.name] ||= node
        declaration.check(node, problems)
      end
      @nodes.each_value do |declaration|
        next if !declaration.required? || seen.has_key?(declaration.name)
        where = parent.try { |node| " in #{node.name.inspect}" }
        problems << Problem.new("missing node #{declaration.name.inspect}#{where}", "add it", parent.try(&.location))
      end
    end

    # Returns the name in *names* closest to *name*, allowing a swap of two
    # letters in short names, or nil.
    protected def self.suggest(name : ::String, names : Enumerable(::String)) : ::String?
      Levenshtein.find(name, names, {name.size // 3, 2}.max)
    end

    private def values(arguments : Tuple) : Array(Value)
      list = [] of Value
      arguments.each { |argument| list << argument.as(Value) }
      list
    end

    # Returns the declaration of a string value; :ditto: for the kinds below.
    def self.string(name : ::String, *, choices : Array(::String) = [] of ::String, nilable : Bool = false,
                    doc : ::String = "") : Value
      Value.new(name, Kind::String, choices: choices, nilable: nilable, doc: doc)
    end

    # :ditto:
    def self.integer(name : ::String, *, min : Number? = nil, max : Number? = nil, nilable : Bool = false,
                     doc : ::String = "") : Value
      Value.new(name, Kind::Integer, min: min, max: max, nilable: nilable, doc: doc)
    end

    # :ditto:
    def self.float(name : ::String, *, min : Number? = nil, max : Number? = nil, nilable : Bool = false,
                   doc : ::String = "") : Value
      Value.new(name, Kind::Float, min: min, max: max, nilable: nilable, doc: doc)
    end

    # :ditto:
    def self.bool(name : ::String, *, nilable : Bool = false, doc : ::String = "") : Value
      Value.new(name, Kind::Bool, nilable: nilable, doc: doc)
    end

    # :ditto:
    def self.any(name : ::String, *, nilable : Bool = true, doc : ::String = "") : Value
      Value.new(name, Kind::Any, nilable: nilable, doc: doc)
    end
  end
end
