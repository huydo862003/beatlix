use ecs::EcsStorage;
use glam::Vec2;

#[ecs_macros::world]
pub struct LightWorld {
  storage: EcsStorage,
  /// Scene entity ID strings, indexed by SceneEntityIdComponent.index
  pub entity_ids: Vec<String>,
  pub blocker_polygons: Vec<Vec<Vec2>>,
  pub surface_polygons: Vec<Vec<Vec2>>,
}

impl Default for LightWorld {
  fn default() -> Self {
    Self::new()
  }
}

impl LightWorld {
  pub fn new() -> Self {
    Self {
      storage: EcsStorage::new(),
      entity_ids: Vec::new(),
      blocker_polygons: Vec::new(),
      surface_polygons: Vec::new(),
    }
  }

  /// Append polygons to the blocker pool, return (start_index, count)
  pub fn push_blocker_polygons(&mut self, polygons: Vec<Vec<Vec2>>) -> (u32, u32) {
    let start = self.blocker_polygons.len() as u32;
    let count = polygons.len() as u32;
    self.blocker_polygons.extend(polygons);
    (start, count)
  }

  /// Slice into the blocker pool by start index and count
  pub fn get_blocker_polygons(&self, start: u32, count: u32) -> &[Vec<Vec2>] {
    &self.blocker_polygons[start as usize..(start + count) as usize]
  }

  /// Append a surface polygon, return its index
  pub fn push_surface_polygon(&mut self, polygon: Vec<Vec2>) -> u32 {
    let index = self.surface_polygons.len() as u32;
    self.surface_polygons.push(polygon);
    index
  }

  /// Look up a surface polygon by index, None if out of bounds
  pub fn get_surface_polygon(&self, index: u32) -> Option<&[Vec2]> {
    self.surface_polygons.get(index as usize).map(Vec::as_slice)
  }
}
