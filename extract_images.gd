
extends SceneTree

func _ready() -> void:
    var assets = load("res://MiniWorld/miniworld_assets.tres")
    if assets:
        var texture_list = assets.texture_list
        for tex_asset in texture_list:
            var albedo = tex_asset.albedo_texture
            var normal = tex_asset.normal_texture
            if albedo and albedo.has_method("get_image"):
                var img = albedo.get_image()
                if img:
                    img.save_png("res://MiniWorld/mini_world_albedo.png")
                    print("Saved albedo: ", img.get_size())
            if normal and normal.has_method("get_image"):
                var img = normal.get_image()
                if img:
                    img.save_png("res://MiniWorld/mini_world_normal.png")
                    print("Saved normal: ", img.get_size())
    else:
        print("Failed to load assets")
    quit()
