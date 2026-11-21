use ecs::EcsWorld;
use glam::{Vec2, Vec3, Vec4};
use serde::Deserialize;
use tsify_next::Tsify;

use crate::archetype::{
  EmitterArchetype, OpaqueArchetype, PointEmitterArchetype, SurfaceArchetype,
};
use crate::component::{
  DirectionalEmitterComponent, OpaqueComponent, PointEmitterComponent, SceneEntityIdComponent,
  ScreenBoundsComponent, SurfaceComponent,
};
use crate::geometry::holes::subtract_holes;
use crate::geometry::tessellate::tessellate_shape;
use crate::geometry::{CameraConfig, Rect2D, Shape2D};
use crate::world::LightWorld;

#[derive(Tsify, Deserialize)]
#[tsify(from_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct SceneInput {
  pub entities: Vec<SceneEntity>,
  #[tsify(optional)]
  #[serde(default = "default_ambient")]
  pub ambient: f32,
  #[tsify(optional)]
  pub camera: Option<CameraConfig>,
}

fn default_ambient() -> f32 {
  0.03
}

#[derive(Tsify, Deserialize)]
#[tsify(from_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct SceneEntity {
  pub id: String,
  pub bounds: Rect2D,
  pub depth: f32,
  #[tsify(optional)]
  pub depth_far: Option<f32>,
  #[tsify(optional)]
  pub emitter: Option<EmitterConfig>,
  #[tsify(optional)]
  pub opaque: Option<OpaqueConfig>,
  #[tsify(optional)]
  pub surface: Option<SurfaceConfig>,
}

#[derive(Tsify, Deserialize)]
#[tsify(from_wasm_abi)]
#[serde(
  rename_all = "camelCase",
  rename_all_fields = "camelCase",
  tag = "type"
)]
pub enum EmitterConfig {
  Directional {
    direction: [f32; 3],
    color: [f32; 4],
    intensity: f32,
    #[tsify(optional)]
    #[serde(default = "default_directional_softness")]
    softness: f32,
  },
  Point {
    color: [f32; 4],
    intensity: f32,
    radius: f32,
    #[tsify(optional)]
    #[serde(default = "default_point_softness")]
    softness: f32,
  },
}

fn default_directional_softness() -> f32 {
  0.025
}

fn default_point_softness() -> f32 {
  0.04
}

#[derive(Tsify, Deserialize, Default)]
#[tsify(from_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct OpaqueConfig {
  #[tsify(optional)]
  #[serde(default)]
  pub shapes: Vec<Shape2D>,
  #[tsify(optional)]
  #[serde(default)]
  pub holes: Vec<Rect2D>,
  /// Extends entity bounds left, right, and upward
  #[tsify(optional)]
  #[serde(default)]
  pub extend_margin: f32,
}

#[derive(Tsify, Deserialize)]
#[tsify(from_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct SurfaceConfig {
  pub normal: [f32; 3],
  pub base_reflectance: f32,
  #[tsify(optional)]
  pub shape: Option<Shape2D>,
}

/// Populate a LightWorld by spawning ECS entities for each emitter, blocker, and surface
pub fn populate_world(world: &mut LightWorld, scene: &SceneInput) {
  for (entity_index, entity) in scene.entities.iter().enumerate() {
    world.entity_ids.push(entity.id.clone());
    let scene_entity_id = SceneEntityIdComponent {
      index: entity_index as u32,
    };
    let bounds = ScreenBoundsComponent {
      rect: entity.bounds,
      depth: entity.depth,
      depth_far: entity.depth_far.unwrap_or(0.0),
    };

    if let Some(ref emitter_config) = entity.emitter {
      match emitter_config {
        EmitterConfig::Directional {
          direction,
          color,
          intensity,
          softness,
        } => {
          world.spawn(EmitterArchetype {
            scene_entity_id,
            bounds,
            emitter: DirectionalEmitterComponent {
              direction: Vec3::from_array(*direction),
              color: Vec4::from_array(*color),
              intensity: *intensity,
              softness: *softness,
            },
          });
        }
        EmitterConfig::Point {
          color,
          intensity,
          radius,
          softness,
        } => {
          world.spawn(PointEmitterArchetype {
            scene_entity_id,
            bounds,
            emitter: PointEmitterComponent {
              color: Vec4::from_array(*color),
              intensity: *intensity,
              radius: *radius,
              softness: *softness,
            },
          });
        }
      }
    }

    if let Some(ref opaque_config) = entity.opaque {
      let polygons = build_opaque_polygons(&bounds, opaque_config);
      let (polygon_start, polygon_count) = world.push_blocker_polygons(polygons);

      world.spawn(OpaqueArchetype {
        scene_entity_id,
        bounds,
        opaque: OpaqueComponent {
          polygon_start,
          polygon_count,
        },
      });
    }

    if let Some(ref surface_config) = entity.surface {
      let shape_index = surface_config
        .shape
        .as_ref()
        .and_then(|shape| tessellate_shape(shape).into_iter().next())
        .map(|polygon| {
          let screen_polygon = polygon
            .into_iter()
            .map(|vertex| bounds.rect.map_to_screen(vertex))
            .collect();
          world.push_surface_polygon(screen_polygon)
        })
        .unwrap_or(u32::MAX);

      world.spawn(SurfaceArchetype {
        scene_entity_id,
        bounds,
        surface: SurfaceComponent {
          normal: Vec3::from_array(surface_config.normal),
          base_reflectance: surface_config.base_reflectance,
          shape_index,
        },
      });
    }
  }
}

/// Tessellate or subtract opaque geometry from shapes, holes, or plain bounds
fn build_opaque_polygons(
  bounds: &ScreenBoundsComponent,
  opaque_config: &OpaqueConfig,
) -> Vec<Vec<Vec2>> {
  if !opaque_config.shapes.is_empty() {
    let mut polygons = Vec::new();
    for shape in &opaque_config.shapes {
      for local_polygon in tessellate_shape(shape) {
        let screen_polygon = local_polygon
          .into_iter()
          .map(|vertex| bounds.rect.map_to_screen(vertex))
          .collect();
        polygons.push(screen_polygon);
      }
    }
    return polygons;
  }

  let margin = opaque_config.extend_margin.max(0.0);
  let outer = Rect2D {
    left: bounds.rect.left - margin,
    top: bounds.rect.top - margin,
    width: bounds.rect.width + 2.0 * margin,
    height: bounds.rect.height + margin,
  };

  if !opaque_config.holes.is_empty() {
    return subtract_holes(outer, &opaque_config.holes)
      .into_iter()
      .map(|rect| rect.to_quad().to_vec())
      .collect();
  }

  vec![outer.to_quad().to_vec()]
}
