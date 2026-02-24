; Classes, structs, enums, extensions (all use class_declaration in this grammar)
(class_declaration
  name: (type_identifier) @name.definition.class) @definition.class

; Protocols
(protocol_declaration
  name: (type_identifier) @name.definition.interface) @definition.interface

; Methods inside class/struct/enum bodies
(class_declaration
    (class_body
        [
            (function_declaration
                name: (simple_identifier) @name.definition.method
            )
            (subscript_declaration
                (parameter (simple_identifier) @name.definition.method)
            )
            (init_declaration "init" @name.definition.method)
            (deinit_declaration "deinit" @name.definition.method)
        ]
    )
) @definition.method

; Methods inside enum bodies
(class_declaration
    (enum_class_body
        [
            (function_declaration
                name: (simple_identifier) @name.definition.method
            )
            (init_declaration "init" @name.definition.method)
        ]
    )
) @definition.method

; Protocol method declarations
(protocol_declaration
    (protocol_body
        [
            (protocol_function_declaration
                name: (simple_identifier) @name.definition.method
            )
            (subscript_declaration
                (parameter (simple_identifier) @name.definition.method)
            )
            (init_declaration "init" @name.definition.method)
        ]
    )
) @definition.method

; Properties inside class/struct bodies
(class_declaration
    (class_body
        [
            (property_declaration
                (pattern (simple_identifier) @name.definition.property)
            )
        ]
    )
) @definition.property

; Enum cases
(class_declaration
    (enum_class_body
        (enum_entry
            (simple_identifier) @name.definition.property
        )
    )
) @definition.property

; Top-level properties
(property_declaration
    (pattern (simple_identifier) @name.definition.property)
) @definition.property

; Top-level functions
(function_declaration
    name: (simple_identifier) @name.definition.function) @definition.function

; Type aliases
(typealias_declaration
    name: (type_identifier) @name.definition.type) @definition.type

; References: type annotations
(type_annotation
    (user_type
        (type_identifier) @name.reference.type)) @reference.type

; References: inheritance
(inheritance_specifier
    (user_type
        (type_identifier) @name.reference.type)) @reference.type

; References: function calls
(call_expression
    (simple_identifier) @name.reference.call) @reference.call
