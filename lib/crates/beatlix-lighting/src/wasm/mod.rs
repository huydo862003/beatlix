pub mod input;
pub mod output;

use wasm_bindgen::prelude::*;

use crate::derived::compute_lighting as derive_lighting;
use crate::derived::types::{
  LightContributionResult, LightFillResult, LightingResult, ShadowLayerResult,
  SurfaceLightingResult,
};
use crate::world::LightWorld;
use input::{SceneInput, populate_world};
use output::{LightContribution, LightFill, LightingOutput, ShadowLayer, SurfaceLighting};

/// Wasm entry point that deserializes a TS scene and returns lighting output for the renderer
#[wasm_bindgen(js_name = "computeLighting")]
pub fn compute_lighting(scene: SceneInput) -> LightingOutput {
  console_error_panic_hook::set_once();

  let mut world = LightWorld::new();
  populate_world(&mut world, &scene);

  let camera = scene.camera.unwrap_or_default();
  let result = derive_lighting(&world, scene.ambient, camera);

  convert_output(result)
}

fn convert_output(result: LightingResult) -> LightingOutput {
  LightingOutput {
    surfaces: result.surfaces.into_iter().map(convert_surface).collect(),
  }
}

fn convert_surface(surface: SurfaceLightingResult) -> SurfaceLighting {
  SurfaceLighting {
    entity_id: surface.entity_id,
    lights: surface.lights.into_iter().map(convert_light).collect(),
    foreground_cutouts: surface
      .foreground_cutouts
      .into_iter()
      .map(|polygon| {
        polygon
          .into_iter()
          .map(|vertex| [vertex.x, vertex.y])
          .collect()
      })
      .collect(),
    ambient: surface.ambient,
  }
}

fn convert_light(light: LightContributionResult) -> LightContribution {
  LightContribution {
    lit_polygon: light
      .lit_polygon
      .into_iter()
      .map(|vertex| [vertex.x, vertex.y])
      .collect(),
    fill: match light.fill {
      LightFillResult::Solid { color } => LightFill::Solid {
        color: color.to_array(),
      },
      LightFillResult::Radial {
        center,
        radius,
        inner_color,
        outer_color,
      } => LightFill::Radial {
        center_x: center.x,
        center_y: center.y,
        radius,
        inner_color: inner_color.to_array(),
        outer_color: outer_color.to_array(),
      },
    },
    edge_blur_radius: light.edge_blur_radius,
    shadow_layers: light
      .shadow_layers
      .into_iter()
      .map(|layer: ShadowLayerResult| ShadowLayer {
        blur: layer.blur,
        polygons: layer
          .polygons
          .into_iter()
          .map(|polygon| {
            polygon
              .into_iter()
              .map(|vertex| [vertex.x, vertex.y])
              .collect()
          })
          .collect(),
      })
      .collect(),
  }
}
