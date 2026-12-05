<script setup lang="ts">
import {
  onUnmounted, useTemplateRef, watchEffect,
} from 'vue';
import {
  useElementBounding,
} from '@vueuse/core';
import WallSvg from './wall.svg?component';
import {
  useRendererContext,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomWallComposite',
});

const renderer = useRendererContext();

const wallRef = useTemplateRef<HTMLElement>('wall');
const windowSlotRef = useTemplateRef<HTMLElement>('windowSlot');

const wallBounds = useElementBounding(wallRef);
const windowBounds = useElementBounding(windowSlotRef);
const containerBounds = useElementBounding(renderer.containerRef);

watchEffect(() => {
  if (containerBounds.width.value === 0 || containerBounds.height.value === 0) {
    return;
  }
  if (wallBounds.width.value === 0) return;

  const containerWidth = containerBounds.width.value;
  const containerHeight = containerBounds.height.value;
  const containerLeft = containerBounds.x.value;
  const containerTop = containerBounds.y.value;

  const holeWidth = windowBounds.width.value / containerWidth;
  const holeHeight = windowBounds.height.value / containerHeight;

  renderer.updateEntity('wall', {
    bounds: {
      left: (wallBounds.x.value - containerLeft) / containerWidth,
      top: (wallBounds.y.value - containerTop) / containerHeight,
      width: wallBounds.width.value / containerWidth,
      height: wallBounds.height.value / containerHeight,
    },
    depth: 0,
    opaque: {
      extendMargin: 2.0,
      holes: 0 < holeWidth && 0 < holeHeight
        ? [
          {
            left: (windowBounds.x.value - containerLeft) / containerWidth,
            top: (windowBounds.y.value - containerTop) / containerHeight,
            width: holeWidth,
            height: holeHeight,
          },
        ]
        : undefined,
    },
    surface: {
      normal: [
        0,
        0,
        1,
      ],
      baseReflectance: 0.45,
    },
  });
});

onUnmounted(() => renderer.removeEntity('wall'));
</script>

<template>
  <div
    ref="wall"
    class="relative w-full h-full overflow-hidden"
  >
    <WallSvg
      class="absolute inset-0 w-full h-full"
      preserveAspectRatio="none"
    />

    <div
      class="absolute inset-0 flex items-end justify-center pb-(--room-sill-gap)"
    >
      <div
        ref="windowSlot"
        class="relative w-(--room-scene-width)"
      >
        <slot />
      </div>
    </div>
  </div>
</template>
