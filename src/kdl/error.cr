module KDL
  # Base class of every error the shard raises.
  class Error < Exception
  end

  # Raised by `KDL.parse` and `KDL.load_file` for text that isn't a KDL
  # document.
  #
  # ```
  # KDL.parse("node {") # raises KDL::Parser::Error: Expected RBRACE, got EOF (1:7)
  # ```
  class ParseError < Error
    # Returns what is wrong, without the place.
    getter reason : String
    # Returns the line, from 1, where the mistake is.
    getter line : Int32
    # Returns the column, from 1, where the mistake is.
    getter column : Int32

    def initialize(@reason : String, @line : Int32, @column : Int32)
      super("#{@reason} (#{@line}:#{@column})")
    end

    # Returns where the mistake is.
    def location : Location
      Location.new(@line, @column)
    end
  end

  # A place in KDL text: a line and a column, both from 1.
  record Location, line : Int32, column : Int32 do
    # Writes the place as `line:column`.
    def to_s(io : IO) : Nil
      io << line << ':' << column
    end
  end
end
