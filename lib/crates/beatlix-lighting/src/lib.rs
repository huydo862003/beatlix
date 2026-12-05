//! beatlix-lighting: 2D shadow-casting engine for a room scene
//!
//! Coordinate system (left-handed, Y-down):
//!   X: right across the screen (0 = left edge, 1 = right edge)
//!   Y: down the screen (0 = top edge, 1 = bottom edge)
//!   Z: away from the back wall toward the viewer (0 = back wall, positive = closer to camera)
//!
//! All screen-space values are normalized to [0, 1]
//! Depth values share the Z axis but are not clamped to [0, 1]

mod archetype;
mod component;
pub mod derived;
pub mod geometry;
pub mod wasm;
mod world;

pub use archetype::*;
pub use component::*;
pub use geometry::{AabbBounds2D, CameraConfig, Rect2D, Shape2D};
pub use world::*;
