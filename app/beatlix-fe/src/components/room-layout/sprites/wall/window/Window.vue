<script setup lang="ts">
import {
  type Component, provide, useTemplateRef,
} from 'vue';
import DefaultFrame from './frame/frame.svg?component';
import WindowSill from './windowsill/WindowSill.vue';
import {
  useSceneEntity,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomWindow',
});

const {
  /** SVG component for the window frame */
  frame = DefaultFrame,
} = defineProps<{
  /** SVG component for the window frame */
  frame?: Component;
}>();

const frameRef = useTemplateRef<HTMLElement>('frameElement');
const frameSvgRef = useTemplateRef<HTMLElement>('frameSvgElement');

provide('windowFrameRef', frameRef);

/* Frame bars block light within the window opening */
useSceneEntity('frame-bars', {
  depth: 0,
  opaque: {
    shapes: [
      {
        type: 'rect',
        left: 0,
        top: 0,
        width: 1,
        height: 8 / 380,
      },
      {
        type: 'rect',
        left: 0,
        top: 372 / 380,
        width: 1,
        height: 8 / 380,
      },
      {
        type: 'rect',
        left: 0,
        top: 0,
        width: 8 / 500,
        height: 1,
      },
      {
        type: 'rect',
        left: 492 / 500,
        top: 0,
        width: 8 / 500,
        height: 1,
      },
      {
        type: 'rect',
        left: 0,
        top: 186 / 380,
        width: 1,
        height: 8 / 380,
      },
      {
        type: 'rect',
        left: 246 / 500,
        top: 0,
        width: 8 / 500,
        height: 1,
      },
    ],
  },
}, frameSvgRef);
</script>

<template>
  <div class="relative">
    <div
      ref="frameElement"
      class="relative overflow-hidden rounded-[2%] max-h-[50dvh] flex items-end"
    >
      <div class="absolute inset-0">
        <slot name="background" />
      </div>

      <div
        ref="frameSvgElement"
        class="relative w-full"
      >
        <component
          :is="frame"
          class="w-full"
        />
      </div>
    </div>

    <div class="mt-[-3%] relative z-10">
      <slot name="sill">
        <WindowSill>
          <template #left>
            <slot name="sill-left" />
          </template>
          <template #center>
            <slot name="sill-center" />
          </template>
          <template #right>
            <slot name="sill-right" />
          </template>
        </WindowSill>
      </slot>
    </div>
  </div>
</template>
