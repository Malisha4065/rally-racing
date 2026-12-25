"""Draws flat pictures (labels, liveries) from shapes and text, using Blender."""
import os

import bpy
from mathutils import Vector


class Sheet:
    """A unit square to draw on. Later shapes cover earlier ones."""

    def __init__(self, name, colors):
        self.scene = bpy.data.scenes.new(name)
        self.height = 0.0
        self.inks = {}
        for ink_name, rgb in colors.items():
            ink = bpy.data.materials.new("ink_" + ink_name)
            if hasattr(ink, "use_nodes"):
                ink.use_nodes = True
            tree = ink.node_tree
            tree.nodes.clear()
            emit, out = tree.nodes.new("ShaderNodeEmission"), tree.nodes.new("ShaderNodeOutputMaterial")
            emit.inputs[0].default_value = (*rgb, 1)
            tree.links.new(emit.outputs[0], out.inputs[0])
            self.inks[ink_name] = ink

    def shape(self, points, ink):
        self.height += .0005
        mesh = bpy.data.meshes.new("shape")
        mesh.from_pydata([(u, v, self.height) for u, v in points], [], [list(range(len(points)))])
        mesh.materials.append(self.inks[ink])
        self.scene.collection.objects.link(bpy.data.objects.new("shape", mesh))

    def rect(self, x0, y0, x1, y1, ink):
        self.shape([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], ink)

    def line(self, points, ink="line", width=.0011):
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            side = (b - a).orthogonal().normalized() * width / 2
            grow = (b - a).normalized() * width / 2
            self.shape([a - side - grow, b - side + grow, b + side + grow, a + side - grow], ink)

    def text(self, words, at, size, ink, shear=.18, align="CENTER", turn=0.0, stretch=1.0):
        self.height += .0005
        curve = bpy.data.curves.new("text", "FONT")
        curve.body, curve.size, curve.align_x, curve.align_y, curve.shear = words, size, align, "CENTER", shear
        curve.offset = size * .018
        curve.materials.append(self.inks[ink])
        obj = bpy.data.objects.new("text", curve)
        obj.location = (*at, self.height)
        obj.rotation_euler.z = turn
        obj.scale.x = stretch
        self.scene.collection.objects.link(obj)

    def render(self, path, pixels, quality=90, samples=6):
        scene = self.scene
        camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
        camera.data.type, camera.data.ortho_scale = "ORTHO", 1.0
        camera.location = (.5, .5, 5)
        scene.collection.objects.link(camera)
        scene.camera = camera
        scene.render.engine = "CYCLES"
        scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.max_bounces = samples, False, 0
        scene.render.threads_mode, scene.render.threads = "FIXED", 6
        scene.view_settings.view_transform = "Standard"
        scene.render.resolution_x = scene.render.resolution_y = pixels
        scene.render.image_settings.file_format = "WEBP"
        scene.render.image_settings.quality = quality
        scene.render.image_settings.color_mode = "RGB"
        scene.render.filepath = path
        os.makedirs(os.path.dirname(path), exist_ok=True)
        bpy.ops.render.render(write_still=True, scene=scene.name)
