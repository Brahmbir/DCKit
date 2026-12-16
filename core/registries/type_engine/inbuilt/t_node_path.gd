# t_node_path.gd
# Built-in NodePath type definition.
# Accessed via TypeRegistry; no class_name.
#
# Supported forms:
#   NodePath()       → NodePath("")
#   NodePath(path)   → e.g. NodePath(Player/Sprite2D:position)
extends "../type_authoring.gd"

const _Str = preload("./t_string.gd")


static func create() -> DCType:
	return (
		DCType
		.new("NodePath", "A [b]path to a node[/b] or a property, e.g. [code]Player/Sprite2D:position[/code].")
		.returns(TYPE_NODE_PATH)
		.canonical(
			func(v):
				return [String(v)],
		)
		.signature(
			"Empty NodePath",
			[],
			func():
				return NodePath(""),
		)
		.signature(
			"From text",
			[
				part_custom(
					"path",
					"<path>",
					"Node path text, e.g. Player/Sprite2D or ../Camera3D:fov.",
					_Str.extract,
					"path text",
					[TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH],
				),
			],
			func(v):
				return NodePath(v),
		)
	)
