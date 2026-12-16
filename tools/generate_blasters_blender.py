"""
NEXUS AR - Gerador Procedural 3D de Alta Qualidade em Blender 5.2 (GLB PBR + Miniaturas).
Constroi os 6 blasters ficticios originais com perfis poligonais esculpidos (sem primitivas brutas),
modificador Bevel com suavizacao de normais, texturas PBR procedurais (albedo, metallic, roughness, bump),
cores de nucleo luminoso distintas, hierarquia animavel (WeaponRoot -> BodyGroup, HatchPivot, EnergyCellPivot, MuzzlePoint),
alem do drone 3D de treinamento e do pedestal holografico.
"""
import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

ROOT = Path(r"C:\Users\Aksel\projetos\nexus ar")
MODEL_DIR = ROOT / "assets" / "models"
TEX_DIR = ROOT / "assets" / "textures"
MODEL_DIR.mkdir(parents=True, exist_ok=True)
TEX_DIR.mkdir(parents=True, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_mat(name, base_color, metallic=0.15, roughness=0.30, emission=None, emission_strength=0.0, coat=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if coat > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.12
    if emission is not None and emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def finalize_bevel_mesh(obj, bevel_width=0.004, segments=2):
    """Applies clean chamfered bevel modifier and smooth angle shading."""
    if bevel_width > 0.0:
        mod = obj.modifiers.new("Chamfer", 'BEVEL')
        mod.width = bevel_width
        mod.segments = segments
        mod.limit_method = 'ANGLE'
        mod.angle_limit = math.radians(32)
        mod.harden_normals = False
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)
    for p in obj.data.polygons:
        p.use_smooth = True


def add_extruded_profile(name, pts_yz, width_x, x_center=0.0, taper_top=1.0, bevel=0.004, mat=None, parent=None):
    """
    Creates a sleek hard-surface sci-fi hull by extruding a 2D (Y, Z) polygon profile along X,
    with optional upper width taper (sleek angled sci-fi silhouette!).
    Y = forward (+Y in Blender -> -Z in Godot), Z = up (+Z in Blender -> +Y in Godot).
    """
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    z_min = min(p[1] for p in pts_yz)
    z_max = max(p[1] for p in pts_yz)
    z_span = max(1e-4, z_max - z_min)

    left_verts = []
    right_verts = []
    half = width_x * 0.5
    for (py, pz) in pts_yz:
        t = (pz - z_min) / z_span
        scale_x = 1.0 + (taper_top - 1.0) * t
        hx = half * scale_x
        left_verts.append(bm.verts.new((x_center - hx, py, pz)))
        right_verts.append(bm.verts.new((x_center + hx, py, pz)))

    bm.faces.new(left_verts)
    bm.faces.new(list(reversed(right_verts)))
    n = len(pts_yz)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([left_verts[i], right_verts[i], right_verts[j], left_verts[j]])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    finalize_bevel_mesh(obj, bevel_width=bevel, segments=2)
    return obj


def add_box(name, size, loc, rot=(0, 0, 0), bevel=0.004, mat=None, parent=None):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, 'XYZ')
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    finalize_bevel_mesh(obj, bevel_width=bevel, segments=2)
    return obj


def add_cyl(name, r1, r2, depth, loc, rot=(math.radians(90), 0, 0), segs=32, bevel=0.002, mat=None, parent=None):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, 'XYZ')
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    finalize_bevel_mesh(obj, bevel_width=bevel, segments=2)
    return obj


def add_empty(name, loc=(0, 0, 0), parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(loc)
    if parent:
        obj.parent = parent
    return obj


def add_ergonomic_grip(body, m_grip, m_white, m_dark, m_accent, y_off=-0.10, z_off=-0.02):
    # Contoured angled pistol grip
    pts = [
        (y_off - 0.032, z_off),
        (y_off + 0.036, z_off),
        (y_off + 0.008, z_off - 0.145),
        (y_off - 0.048, z_off - 0.155),
        (y_off - 0.062, z_off - 0.130),
    ]
    add_extruded_profile("GripCore", pts, 0.044, taper_top=1.08, bevel=0.006, mat=m_grip, parent=body)
    # Grip heel cap
    add_extruded_profile("GripHeel", [
        (y_off - 0.056, z_off - 0.145),
        (y_off + 0.016, z_off - 0.138),
        (y_off + 0.010, z_off - 0.165),
        (y_off - 0.052, z_off - 0.172),
    ], 0.052, bevel=0.004, mat=m_white, parent=body)
    # Angled sci-fi trigger guard
    add_extruded_profile("TriggerGuard", [
        (y_off + 0.02, z_off - 0.066),
        (y_off + 0.132, z_off - 0.066),
        (y_off + 0.148, z_off - 0.015),
        (y_off + 0.132, z_off - 0.015),
        (y_off + 0.120, z_off - 0.054),
        (y_off + 0.02, z_off - 0.054),
    ], 0.028, bevel=0.003, mat=m_dark, parent=body)
    # Glowing orange trigger blade
    add_extruded_profile("TriggerBlade", [
        (y_off + 0.065, z_off - 0.012),
        (y_off + 0.082, z_off - 0.012),
        (y_off + 0.068, z_off - 0.048),
        (y_off + 0.052, z_off - 0.045),
    ], 0.014, bevel=0.002, mat=m_accent, parent=body)


def build_blaster(model_id: str, core_rgb):
    clear_scene()
    m_white = make_pbr_mat("ArmorWhite", (0.84, 0.88, 0.92), metallic=0.12, roughness=0.26, coat=0.35)
    m_silver = make_pbr_mat("TitaniumTrim", (0.48, 0.54, 0.60), metallic=0.78, roughness=0.28)
    m_dark = make_pbr_mat("ChassisGunmetal", (0.07, 0.10, 0.13), metallic=0.72, roughness=0.32)
    m_grip = make_pbr_mat("TacticalRubber", (0.04, 0.05, 0.06), metallic=0.05, roughness=0.76)
    m_accent = make_pbr_mat("SafetyOrange", (1.0, 0.30, 0.02), metallic=0.18, roughness=0.28, emission=(1.0, 0.28, 0.01), emission_strength=0.45)
    m_core = make_pbr_mat("EnergyCore", core_rgb, metallic=0.04, roughness=0.10, emission=core_rgb, emission_strength=3.8)
    m_cage = make_pbr_mat("CoreCage", (0.12, 0.20, 0.26), metallic=0.88, roughness=0.20)

    root = add_empty("WeaponRoot", (0, 0, 0))
    body = add_empty("BodyGroup", (0, 0, 0), root)

    add_ergonomic_grip(body, m_grip, m_white, m_dark, m_accent)

    hatch_loc = (0.0, 0.06, 0.088)
    cell_loc = (0.0, 0.15, 0.026)
    cell_len = 0.135
    cell_rad = 0.025
    muzzle_y = 0.39

    if model_id == "pulse":
        # Sleek angled tactical carbine faithfully echoing the hero PULSE blaster in reference boards
        # Dark central core spine split around an open energy-core bay so the glowing cylinder is prominently visible from the side!
        add_extruded_profile("InnerSpineRear", [
            (-0.27, -0.022), (0.085, -0.028), (0.095, 0.080), (-0.18, 0.080), (-0.28, 0.042)
        ], 0.064, taper_top=0.88, bevel=0.005, mat=m_dark, parent=body)
        add_extruded_profile("InnerSpineLowerBay", [
            (0.07, -0.036), (0.33, -0.036), (0.34, -0.006), (0.07, -0.004)
        ], 0.062, bevel=0.004, mat=m_dark, parent=body)
        add_extruded_profile("InnerSpineFront", [
            (0.225, -0.020), (0.33, -0.030), (0.36, 0.020), (0.31, 0.082), (0.225, 0.082)
        ], 0.064, taper_top=0.88, bevel=0.005, mat=m_dark, parent=body)
        # Sculpted angled rear stock (ceramic white armor + dark rubber buttpad)
        add_extruded_profile("StockArmor", [
            (-0.30, -0.040), (-0.13, -0.020), (-0.11, 0.068), (-0.25, 0.058), (-0.31, 0.020)
        ], 0.060, taper_top=0.85, bevel=0.006, mat=m_white, parent=body)
        add_extruded_profile("StockButt", [
            (-0.322, -0.044), (-0.295, -0.040), (-0.304, 0.026), (-0.326, 0.020)
        ], 0.064, bevel=0.004, mat=m_grip, parent=body)
        # Left & Right chamfered white armor plates framing the recessed glowing energy cell window
        for sx in (-1, 1):
            # Rear cheek/side shield
            add_extruded_profile(f"RearShell_{sx}", [
                (-0.14, -0.024), (0.045, -0.024), (0.072, 0.028), (0.030, 0.084), (-0.13, 0.080)
            ], 0.022, x_center=sx*0.038, taper_top=0.9, bevel=0.004, mat=m_white, parent=body)
            # Forward upper nose armor cowl
            add_extruded_profile(f"FrontUpperArmor_{sx}", [
                (0.11, 0.058), (0.31, 0.054), (0.355, 0.024), (0.32, 0.086), (0.14, 0.094)
            ], 0.024, x_center=sx*0.038, bevel=0.004, mat=m_white, parent=body)
            # Forward lower chin shroud
            add_extruded_profile(f"FrontLowerArmor_{sx}", [
                (0.06, -0.046), (0.29, -0.048), (0.33, -0.014), (0.23, -0.010), (0.075, -0.018)
            ], 0.024, x_center=sx*0.036, bevel=0.004, mat=m_white, parent=body)
            # Iconic safety-orange side trim & chevron panel
            add_extruded_profile(f"OrangeSideTrim_{sx}", [
                (0.12, -0.022), (0.24, -0.022), (0.26, -0.006), (0.14, -0.006)
            ], 0.012, x_center=sx*0.048, bevel=0.002, mat=m_accent, parent=body)
            add_extruded_profile(f"OrangeRearTag_{sx}", [
                (-0.07, 0.016), (-0.01, 0.016), (0.005, 0.044), (-0.055, 0.044)
            ], 0.010, x_center=sx*0.049, bevel=0.002, mat=m_accent, parent=body)
            # Glowing mini cyan vent strips near muzzle
            add_box(f"SideVentGlow_{sx}", (0.008, 0.048, 0.008), (sx*0.049, 0.25, 0.022), bevel=0.001, mat=m_core, parent=body)
        # Top tactical Picatinny spine & orange forward ridge
        add_extruded_profile("TopSpine", [
            (-0.15, 0.076), (0.05, 0.076), (0.04, 0.098), (-0.13, 0.098)
        ], 0.042, taper_top=0.82, bevel=0.003, mat=m_dark, parent=body)
        add_extruded_profile("TopFrontAccent", [
            (0.22, 0.082), (0.31, 0.078), (0.30, 0.092), (0.23, 0.094)
        ], 0.044, taper_top=0.80, bevel=0.002, mat=m_accent, parent=body)
        # Sculpted cylindrical plasma emitter muzzle with glowing inner ring
        add_cyl("MuzzleHousing", 0.046, 0.042, 0.052, (0, 0.352, 0.020), mat=m_dark, parent=body)
        add_cyl("MuzzleTitaniumRing", 0.044, 0.044, 0.012, (0, 0.368, 0.020), mat=m_silver, parent=body)
        add_cyl("MuzzleGlowRing", 0.036, 0.034, 0.020, (0, 0.376, 0.020), mat=m_core, parent=body)
        add_cyl("MuzzleBore", 0.024, 0.024, 0.024, (0, 0.378, 0.020), mat=m_dark, parent=body)
        hatch_loc = (0.0, 0.068, 0.088)
        cell_loc = (0.0, 0.155, 0.030)
        cell_len = 0.145
        cell_rad = 0.033
        muzzle_y = 0.395

    elif model_id == "volt":
        # Sleek rapid-fire tactical SMG with twin side capacitors, curved foregrip & micro-holo optic
        add_extruded_profile("SMGSpine", [
            (-0.22, -0.018), (0.28, -0.024), (0.30, 0.020), (0.26, 0.068), (-0.16, 0.066), (-0.23, 0.036)
        ], 0.058, taper_top=0.86, bevel=0.005, mat=m_dark, parent=body)
        add_extruded_profile("CompactStock", [
            (-0.24, -0.032), (-0.11, -0.016), (-0.10, 0.058), (-0.21, 0.052), (-0.25, 0.018)
        ], 0.052, taper_top=0.85, bevel=0.005, mat=m_white, parent=body)
        for sx in (-1, 1):
            add_extruded_profile(f"VoltShell_{sx}", [
                (-0.12, 0.008), (0.25, 0.016), (0.28, 0.058), (-0.10, 0.068)
            ], 0.018, x_center=sx*0.034, bevel=0.003, mat=m_white, parent=body)
            add_cyl(f"SideCapacitor_{sx}", 0.014, 0.012, 0.16, (sx*0.042, 0.21, -0.004), mat=m_core, parent=body)
            add_cyl(f"CapCollar_{sx}", 0.017, 0.017, 0.022, (sx*0.042, 0.27, -0.004), mat=m_dark, parent=body)
            add_box(f"VoltOrange_{sx}", (0.008, 0.065, 0.012), (sx*0.044, -0.02, 0.042), bevel=0.002, mat=m_accent, parent=body)
        # Extended slender precision barrel + orange compensator
        add_cyl("VoltBarrel", 0.020, 0.018, 0.21, (0, 0.36, 0.022), mat=m_dark, parent=body)
        add_cyl("VoltShroud", 0.026, 0.024, 0.08, (0, 0.32, 0.022), mat=m_silver, parent=body)
        add_cyl("VoltCompensator", 0.026, 0.024, 0.046, (0, 0.455, 0.022), mat=m_accent, parent=body)
        add_cyl("VoltMuzzleGlow", 0.018, 0.018, 0.014, (0, 0.478, 0.022), mat=m_core, parent=body)
        # Angled forward grip
        add_extruded_profile("AngledForegrip", [
            (0.16, -0.020), (0.22, -0.020), (0.25, -0.105), (0.20, -0.112)
        ], 0.034, bevel=0.004, mat=m_grip, parent=body)
        # Sleek reflex holo-sight
        add_extruded_profile("HoloFrame", [
            (-0.07, 0.064), (0.03, 0.064), (0.02, 0.112), (-0.055, 0.112)
        ], 0.044, taper_top=0.85, bevel=0.003, mat=m_white, parent=body)
        add_box("HoloGlass", (0.030, 0.012, 0.028), (0, -0.02, 0.092), bevel=0.001, mat=m_core, parent=body)
        hatch_loc = (0.0, 0.06, 0.072)
        cell_loc = (0.0, 0.14, 0.020)
        cell_len = 0.125
        cell_rad = 0.022
        muzzle_y = 0.49

    elif model_id == "nova":
        # Long-barrel concentrated precision railgun blaster with dual accelerator rails & sniper scope
        add_extruded_profile("RailChassis", [
            (-0.30, -0.022), (0.28, -0.028), (0.31, 0.024), (0.27, 0.076), (-0.22, 0.074), (-0.31, 0.036)
        ], 0.064, taper_top=0.86, bevel=0.005, mat=m_dark, parent=body)
        add_extruded_profile("SniperStock", [
            (-0.35, -0.052), (-0.14, -0.022), (-0.13, 0.068), (-0.32, 0.058), (-0.36, 0.012)
        ], 0.054, taper_top=0.84, bevel=0.006, mat=m_white, parent=body)
        add_extruded_profile("CheekPad", [
            (-0.30, 0.056), (-0.16, 0.062), (-0.17, 0.088), (-0.29, 0.084)
        ], 0.046, taper_top=0.78, bevel=0.004, mat=m_grip, parent=body)
        # Twin upper/lower magnetic rail barrels with exposed glowing plasma accelerator strip
        add_extruded_profile("TopRailBlade", [
            (0.22, 0.038), (0.54, 0.034), (0.56, 0.058), (0.24, 0.072)
        ], 0.038, taper_top=0.75, bevel=0.003, mat=m_white, parent=body)
        add_extruded_profile("BottomRailBlade", [
            (0.22, -0.026), (0.52, -0.018), (0.54, 0.006), (0.24, 0.006)
        ], 0.038, taper_top=1.15, bevel=0.003, mat=m_white, parent=body)
        add_box("PlasmaRailChannel", (0.020, 0.31, 0.018), (0, 0.39, 0.022), bevel=0.002, mat=m_core, parent=body)
        for sx in (-1, 1):
            add_extruded_profile(f"NovaPlate_{sx}", [
                (-0.14, -0.016), (0.24, -0.012), (0.27, 0.046), (-0.12, 0.066)
            ], 0.018, x_center=sx*0.036, bevel=0.004, mat=m_white, parent=body)
            add_box(f"NovaCoilAccent_{sx}", (0.010, 0.14, 0.012), (sx*0.045, 0.34, 0.052), bevel=0.002, mat=m_accent, parent=body)
        # Precision optic scope
        add_box("ScopeMountRear", (0.026, 0.024, 0.036), (0, -0.10, 0.086), bevel=0.002, mat=m_silver, parent=body)
        add_box("ScopeMountFront", (0.026, 0.024, 0.036), (0, 0.01, 0.086), bevel=0.002, mat=m_silver, parent=body)
        add_cyl("ScopeBody", 0.022, 0.022, 0.21, (0, -0.04, 0.114), mat=m_dark, parent=body)
        add_cyl("ScopeObjective", 0.022, 0.032, 0.06, (0, 0.085, 0.114), mat=m_dark, parent=body)
        add_cyl("ScopeRingAccent", 0.033, 0.033, 0.010, (0, 0.105, 0.114), mat=m_accent, parent=body)
        add_cyl("ScopeLensGlow", 0.027, 0.027, 0.008, (0, 0.115, 0.114), mat=m_core, parent=body)
        hatch_loc = (0.0, 0.08, 0.076)
        cell_loc = (0.0, 0.16, 0.022)
        cell_len = 0.135
        cell_rad = 0.024
        muzzle_y = 0.565

    elif model_id == "orbit":
        # Sleek compact futuristic energy sidearm with dual floating magnetic halo rings
        add_extruded_profile("PistolFrame", [
            (-0.15, -0.022), (0.17, -0.024), (0.19, 0.010), (0.15, 0.056), (-0.14, 0.056), (-0.16, 0.024)
        ], 0.050, taper_top=0.88, bevel=0.005, mat=m_dark, parent=body)
        add_extruded_profile("PistolSlide", [
            (-0.14, 0.010), (0.16, 0.014), (0.18, 0.054), (-0.12, 0.062)
        ], 0.058, taper_top=0.84, bevel=0.005, mat=m_white, parent=body)
        for sx in (-1, 1):
            add_box(f"SlideOrange_{sx}", (0.008, 0.065, 0.010), (sx*0.031, -0.04, 0.038), bevel=0.002, mat=m_accent, parent=body)
            add_box(f"SlideGlow_{sx}", (0.008, 0.080, 0.007), (sx*0.031, 0.07, 0.028), bevel=0.001, mat=m_core, parent=body)
        # Signature concentric magnetic rings at barrel front
        add_cyl("OrbitCoreBarrel", 0.016, 0.015, 0.11, (0, 0.215, 0.026), mat=m_dark, parent=body)
        add_cyl("OrbitHalo1", 0.036, 0.036, 0.016, (0, 0.210, 0.026), mat=m_core, parent=body)
        add_cyl("OrbitHaloCut1", 0.026, 0.026, 0.020, (0, 0.210, 0.026), mat=m_dark, parent=body)
        add_cyl("OrbitHalo2", 0.032, 0.030, 0.016, (0, 0.248, 0.026), mat=m_white, parent=body)
        add_cyl("OrbitMuzzleTip", 0.015, 0.015, 0.014, (0, 0.272, 0.026), mat=m_core, parent=body)
        hatch_loc = (0.0, -0.02, 0.062)
        cell_loc = (0.0, 0.045, 0.024)
        cell_len = 0.098
        cell_rad = 0.020
        muzzle_y = 0.285

    elif model_id == "titan":
        # Heavy armored rotary multi-barrel plasma cannon with twin side power drums & carry handle
        add_extruded_profile("TitanHull", [
            (-0.26, -0.044), (0.31, -0.048), (0.35, 0.020), (0.30, 0.098), (-0.21, 0.096), (-0.28, 0.044)
        ], 0.104, taper_top=0.88, bevel=0.007, mat=m_dark, parent=body)
        add_extruded_profile("TitanStock", [
            (-0.31, -0.056), (-0.16, -0.038), (-0.15, 0.088), (-0.29, 0.078), (-0.32, 0.018)
        ], 0.084, taper_top=0.86, bevel=0.006, mat=m_white, parent=body)
        # Upper heavy carry handle rail
        add_extruded_profile("CarryHandle", [
            (-0.16, 0.094), (-0.13, 0.144), (0.10, 0.144), (0.13, 0.094),
            (0.09, 0.094), (0.07, 0.122), (-0.10, 0.122), (-0.12, 0.094)
        ], 0.054, taper_top=0.84, bevel=0.004, mat=m_white, parent=body)
        for sx in (-1, 1):
            add_extruded_profile(f"TitanArmor_{sx}", [
                (-0.15, -0.026), (0.28, -0.026), (0.32, 0.052), (0.25, 0.092), (-0.13, 0.086)
            ], 0.024, x_center=sx*0.058, bevel=0.005, mat=m_white, parent=body)
            # Twin side energy drums
            add_cyl(f"PowerDrum_{sx}", 0.042, 0.042, 0.125, (sx*0.082, 0.06, -0.022), mat=m_dark, parent=body)
            add_cyl(f"DrumGlowBand_{sx}", 0.044, 0.044, 0.032, (sx*0.082, 0.06, -0.022), mat=m_core, parent=body)
            add_box(f"TitanStripe_{sx}", (0.012, 0.11, 0.018), (sx*0.072, 0.21, 0.054), bevel=0.002, mat=m_accent, parent=body)
        # Tri-barrel heavy rotary plasma cluster
        for idx, (bx, bz) in enumerate([(0.0, 0.046), (-0.028, 0.000), (0.028, 0.000)]):
            add_cyl(f"RotaryBarrel_{idx}", 0.017, 0.016, 0.21, (bx, 0.41, bz), mat=m_dark, parent=body)
            add_cyl(f"RotaryGlow_{idx}", 0.013, 0.013, 0.016, (bx, 0.515, bz), mat=m_core, parent=body)
        add_cyl("BarrelClampFront", 0.056, 0.054, 0.030, (0, 0.45, 0.018), mat=m_silver, parent=body)
        add_cyl("BarrelClampRear", 0.058, 0.058, 0.026, (0, 0.36, 0.018), mat=m_white, parent=body)
        hatch_loc = (0.0, 0.10, 0.098)
        cell_loc = (0.0, 0.19, 0.036)
        cell_len = 0.145
        cell_rad = 0.028
        muzzle_y = 0.525

    else:  # spectra
        # Experimental stealth phase blaster with split tri-prong tuning-fork barrel & floating crystal
        add_extruded_profile("SpectraHull", [
            (-0.27, -0.030), (0.24, -0.020), (0.28, 0.026), (0.23, 0.074), (-0.19, 0.072), (-0.28, 0.030)
        ], 0.064, taper_top=0.82, bevel=0.006, mat=m_dark, parent=body)
        add_extruded_profile("StealthStock", [
            (-0.31, -0.048), (-0.14, -0.024), (-0.13, 0.064), (-0.27, 0.056), (-0.32, 0.010)
        ], 0.052, taper_top=0.80, bevel=0.005, mat=m_white, parent=body)
        for sx in (-1, 1):
            add_extruded_profile(f"StealthWing_{sx}", [
                (-0.12, 0.002), (0.24, 0.018), (0.27, 0.060), (-0.09, 0.072)
            ], 0.020, x_center=sx*0.038, bevel=0.004, mat=m_white, parent=body)
            # Swept tuning-fork emitter prongs
            add_extruded_profile(f"SideProng_{sx}", [
                (0.22, -0.006), (0.44, 0.004), (0.46, 0.022), (0.24, 0.024)
            ], 0.016, x_center=sx*0.046, bevel=0.003, mat=m_white, parent=body)
            add_box(f"ProngStrip_{sx}", (0.008, 0.19, 0.008), (sx*0.036, 0.34, 0.012), bevel=0.001, mat=m_core, parent=body)
        add_extruded_profile("TopProng", [
            (0.21, 0.056), (0.45, 0.058), (0.47, 0.074), (0.23, 0.078)
        ], 0.022, taper_top=0.72, bevel=0.003, mat=m_white, parent=body)
        add_box("TopAccent", (0.024, 0.08, 0.010), (0, 0.29, 0.080), bevel=0.002, mat=m_accent, parent=body)
        # Floating hexagonal phase crystal suspended between the 3 prongs
        add_cyl("PhaseCrystalFront", 0.022, 0.003, 0.095, (0, 0.405, 0.026), segs=6, bevel=0.001, mat=m_core, parent=body)
        add_cyl("PhaseCrystalBack", 0.005, 0.022, 0.065, (0, 0.325, 0.026), segs=6, bevel=0.001, mat=m_core, parent=body)
        hatch_loc = (0.0, 0.045, 0.076)
        cell_loc = (0.0, 0.125, 0.024)
        cell_len = 0.130
        cell_rad = 0.024
        muzzle_y = 0.46

    # --- Articulated Reload Hatch (flips upward during reload!) ---
    hatch_pivot = add_empty("HatchPivot", hatch_loc, root)
    rel_y = cell_loc[1] - hatch_loc[1]
    add_extruded_profile("HatchCover", [
        (rel_y - cell_len*0.52, -0.006),
        (rel_y + cell_len*0.56, -0.006),
        (rel_y + cell_len*0.48, 0.014),
        (rel_y - cell_len*0.44, 0.014),
    ], 0.058, taper_top=0.82, bevel=0.003, mat=m_white, parent=hatch_pivot)
    add_box("HatchOrangeLatch", (0.034, 0.028, 0.010), (0, rel_y + cell_len*0.36, 0.016), bevel=0.002, mat=m_accent, parent=hatch_pivot)

    # --- Removable Glowing Cylindrical Energy Cell (ejects & dissolves during reload!) ---
    cell_pivot = add_empty("EnergyCellPivot", cell_loc, root)
    add_cyl("CellPlasmaCore", cell_rad, cell_rad, cell_len * 0.72, (0, 0, 0), segs=28, bevel=0.001, mat=m_core, parent=cell_pivot)
    add_cyl("CellCapFront", cell_rad * 1.14, cell_rad * 1.10, cell_len * 0.18, (0, cell_len * 0.40, 0), segs=28, bevel=0.002, mat=m_dark, parent=cell_pivot)
    add_cyl("CellCapRear", cell_rad * 1.10, cell_rad * 1.14, cell_len * 0.18, (0, -cell_len * 0.40, 0), segs=28, bevel=0.002, mat=m_dark, parent=cell_pivot)
    add_cyl("CellBandMid", cell_rad * 1.08, cell_rad * 1.08, 0.014, (0, 0, 0), segs=28, bevel=0.001, mat=m_cage, parent=cell_pivot)
    add_cyl("CellBandFront", cell_rad * 1.12, cell_rad * 1.12, 0.010, (0, cell_len * 0.24, 0), segs=28, bevel=0.001, mat=m_silver, parent=cell_pivot)
    add_cyl("CellBandRear", cell_rad * 1.12, cell_rad * 1.12, 0.010, (0, -cell_len * 0.24, 0), segs=28, bevel=0.001, mat=m_silver, parent=cell_pivot)

    # --- Muzzle emitter empty ---
    add_empty("MuzzlePoint", (0.0, muzzle_y, 0.022), root)

    # Export GLB
    bpy.ops.export_scene.gltf(
        filepath=str(MODEL_DIR / f"blaster_{model_id}.glb"),
        export_format='GLB',
        export_yup=True,
        export_apply=False,
        export_materials='EXPORT',
    )

    # Studio transparent thumbnail render (well-framed, full weapon visible, rich contrast!)
    render_thumbnail(model_id, core_rgb, TEX_DIR / f"thumb_{model_id}.png")


def render_thumbnail(model_id: str, core_rgb, out_path: Path):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 512
    scene.render.resolution_y = 320
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.view_settings.view_transform = 'AgX'
    try:
        scene.view_settings.look = 'AgX - Medium High Contrast'
    except Exception:
        pass
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 48

    # Crisp 3-point sci-fi studio lighting
    def add_area(name, loc, target, energy, size, color):
        ld = bpy.data.lights.new(name, type='AREA')
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(target) - lo.location).to_track_quat('-Z', 'Y').to_euler()

    add_area("Key", (1.2, 0.2, 1.0), (0, 0.08, 0), 110.0, 1.2, (1.0, 0.96, 0.92))
    add_area("CoreRim", (-1.1, 0.8, 0.7), (0, 0.08, 0), 85.0, 0.9, core_rgb)
    add_area("CoolFill", (0.7, -1.0, -0.5), (0, 0.08, 0), 42.0, 1.5, (0.35, 0.75, 1.0))

    cam_data = bpy.data.cameras.new("ThumbCam")
    cam_data.lens = 50.0
    cam = bpy.data.objects.new("ThumbCam", cam_data)
    bpy.context.collection.objects.link(cam)

    # Frame cleanly so entire blaster fits comfortably with margins
    dist = 1.48 if model_id in ("nova", "titan", "spectra") else (1.02 if model_id == "orbit" else 1.22)
    center_y = 0.13 if model_id in ("nova", "titan", "spectra") else (0.05 if model_id == "orbit" else 0.06)
    cam.location = Vector((dist * 0.92, center_y + dist * 0.34, dist * 0.18))
    cam.rotation_euler = (Vector((0.0, center_y, -0.01)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam

    world = bpy.data.worlds.new("StudioWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.03, 0.06, 0.10, 1.0)
        bg.inputs["Strength"].default_value = 0.7
    scene.world = world

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def build_training_drone():
    clear_scene()
    m_dark = make_pbr_mat("DroneDark", (0.06, 0.10, 0.14), metallic=0.78, roughness=0.28)
    m_white = make_pbr_mat("DroneWhite", (0.86, 0.90, 0.94), metallic=0.16, roughness=0.24, coat=0.3)
    m_cyan = make_pbr_mat("DroneCyan", (0.0, 0.90, 0.96), metallic=0.05, roughness=0.12, emission=(0.0, 0.90, 0.96), emission_strength=7.0)
    m_mag = make_pbr_mat("DroneCore", (1.0, 0.18, 0.65), metallic=0.05, roughness=0.10, emission=(1.0, 0.18, 0.65), emission_strength=8.5)

    root = add_empty("DroneRoot", (0, 0, 0))
    for i in range(6):
        ang = math.radians(i * 60)
        x = 0.30 * math.cos(ang)
        z = 0.30 * math.sin(ang)
        add_box(f"RingSeg_{i}", (0.28, 0.028, 0.038), (x, 0.0, z), rot=(0, ang + math.radians(90), 0), bevel=0.005, mat=m_cyan, parent=root)
        add_box(f"RingArmor_{i}", (0.16, 0.048, 0.052), (x*1.08, -0.01, z*1.08), rot=(0, ang + math.radians(90), 0), bevel=0.006, mat=m_white, parent=root)
    add_cyl("DroneHub", 0.15, 0.14, 0.065, (0, -0.015, 0), segs=32, mat=m_dark, parent=root)
    add_cyl("DroneCoreDisc", 0.098, 0.098, 0.026, (0, 0.018, 0), segs=32, mat=m_mag, parent=root)
    add_cyl("DroneInnerPin", 0.034, 0.034, 0.036, (0, 0.024, 0), segs=24, mat=m_cyan, parent=root)
    for sx in (-1, 1):
        add_box(f"ThrusterPod_{sx}", (0.075, 0.13, 0.078), (sx*0.38, -0.02, 0.0), bevel=0.008, mat=m_dark, parent=root)
        add_cyl(f"ThrusterGlow_{sx}", 0.026, 0.026, 0.018, (sx*0.38, -0.09, 0.0), segs=24, mat=m_cyan, parent=root)

    bpy.ops.export_scene.gltf(filepath=str(MODEL_DIR / "training_drone.glb"), export_format='GLB', export_yup=True)


def build_hologram_pedestal():
    clear_scene()
    m_base = make_pbr_mat("PedBase", (0.03, 0.08, 0.13), metallic=0.84, roughness=0.22)
    m_glow = make_pbr_mat("PedGlow", (0.0, 0.90, 0.96), metallic=0.05, roughness=0.10, emission=(0.0, 0.90, 0.96), emission_strength=3.6)
    root = add_empty("PedestalRoot", (0, 0, 0))
    # Dark beveled disc on top + glowing cyan outer rim & hollow inner ring!
    add_cyl("GlowRingOuter", 0.455, 0.455, 0.012, (0, 0, -0.014), rot=(0, 0, 0), segs=64, bevel=0.001, mat=m_glow, parent=root)
    add_cyl("BasePlate", 0.435, 0.415, 0.024, (0, 0, -0.006), rot=(0, 0, 0), segs=64, bevel=0.003, mat=m_base, parent=root)
    add_cyl("GlowRingInner", 0.275, 0.275, 0.006, (0, 0, 0.007), rot=(0, 0, 0), segs=64, bevel=0.001, mat=m_glow, parent=root)
    add_cyl("InnerCap", 0.258, 0.258, 0.009, (0, 0, 0.0075), rot=(0, 0, 0), segs=64, bevel=0.001, mat=m_base, parent=root)
    bpy.ops.export_scene.gltf(filepath=str(MODEL_DIR / "hologram_pedestal.glb"), export_format='GLB', export_yup=True)


def main():
    blasters = [
        ("pulse",   (0.00, 0.90, 0.94)),
        ("volt",    (0.00, 0.98, 0.48)),
        ("nova",    (1.00, 0.40, 0.05)),
        ("orbit",   (0.18, 0.58, 1.00)),
        ("titan",   (1.00, 0.20, 0.20)),
        ("spectra", (0.70, 0.36, 1.00)),
    ]
    for model_id, rgb in blasters:
        print(f"Building sleek sculpted blaster: {model_id}")
        build_blaster(model_id, rgb)

    build_training_drone()
    build_hologram_pedestal()
    print("All upgraded Blender 3D models & studio thumbnails completed!")


if __name__ == "__main__":
    main()
