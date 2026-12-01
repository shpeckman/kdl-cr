# KDL

This is a Crystal implementation of the [KDL Document Language](https://kdl.dev/),
version 2.0. It passes the official kdl-org test suite.

This fork (shpeckman/kdl-cr) adds source locations, a single error
hierarchy and `KDL::Schema`, a data-driven declaration of the nodes a
document may hold. It also fixes signed hexadecimal, octal and binary
integers (`-0x10`), identifiers with a leading `+` (`+x`), and the quoting
of strings that would read back as keywords or numbers.

## Installation

1. Add the dependency to your `shard.yml`:

   ```yaml
   dependencies:
     kdl:
       github: shpeckman/kdl-cr
   ```

2. Run `shards install`

## Usage

```crystal
require "kdl"

document = KDL.parse(a_string)     # => KDL::Document
document = KDL.load_file("a.kdl")  # => KDL::Document
document.to_s                      # => the document in normalized KDL
```

### Errors

Every error the shard raises is a `KDL::Error`. Syntax errors are a
`KDL::ParseError` with `reason`, `line`, `column` and `location`; the
message reads `reason (line:column)`.

```crystal
begin
  KDL.parse("a \"b")
rescue error : KDL::ParseError
  error.location # => KDL::Location(@line=1, @column=5)
end
```

### Locations

Parsed nodes and values know where they start, as a `KDL::Location` (line
and column, both from 1, columns in characters). Built ones have none.

| Method | Location of |
|---|---|
| `Node#location` | the node, its type annotation included |
| `Value#location` | the argument or property value, its type included |
| `Node#property_locations[key]` | the property key |

### Schema

`KDL::Schema` declares the nodes a document may hold: their positional
arguments, a rest argument, properties and children. A schema is plain
data, so a program can build it at run time from its own registries.
`#check` returns every problem with its location, and a hint where one
helps, such as a near name.

```crystal
schema = KDL::Schema.new
schema.node "gap", KDL::Schema.integer("pixels", min: 0)
schema.node "overflow", KDL::Schema.string("mode", choices: ["accept", "tab", "scroll"])
schema.node "output", KDL::Schema.string("name"), repeated: true do |output|
  output.node "scale", KDL::Schema.float("scale", min: 0.1)
end
schema.node "binds", open: true do |binds|
end

schema.check(KDL.parse("gap -1\noverflow tba")).map(&.to_s)
# => ["1:5: pixels must be at least 0, got -1",
#     "2:10: expected one of accept, tab, scroll for mode, got tba (did you mean \"tab\"?)"]
```

| Declaration | Meaning |
|---|---|
| `Schema.string`, `integer`, `float`, `bool`, `any` (*name*) | a value; `choices:`, `min:`, `max:`, `nilable:`, `doc:` |
| `node(name, *arguments)` | a node with these positional arguments |
| `required_arguments:` | how many arguments must be given (default all) |
| `rest:` | a value declaration for any further arguments |
| `properties:`, `required_properties:` | properties by name, and those that must be given |
| `repeated:`, `required:` | whether the node may repeat, and must appear |
| block | children, as a nested schema; `open: true` allows undeclared children unchecked |
| `other=` | the declaration of nodes with any undeclared name |

Problems found: unknown nodes and properties, wrong value kinds, values out
of range or not among the choices, `#null` where not allowed, too many or
too few arguments, missing properties, missing required nodes, repeated
nodes, and children where none are declared.

## Contributing

1. Fork it (<https://github.com/shpeckman/kdl-cr/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## Contributors

- [Danielle Smith](https://github.com/danini-the-panini) - creator and maintainer
- [shpeckman](https://github.com/shpeckman) - locations, errors and schema (fork)

The conformance specs run the official test suite from the `spec/kdl-org`
submodule: `git submodule update --init`, then `crystal spec`.
