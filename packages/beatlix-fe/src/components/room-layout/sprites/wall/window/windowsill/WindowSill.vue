<script setup lang="ts">
import {
  type Component, useTemplateRef,
} from 'vue';
import DefaultSill from './assets/windowsill.svg?component';
import {
  useSceneEntity,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomWindowSill',
});

const {
  /** SVG component for the sill */
  sill = DefaultSill,
} = defineProps<{
  /** SVG component for the sill */
  sill?: Component;
}>();

const sillRef = useTemplateRef<HTMLElement>('sillElement');

useSceneEntity('window-sill', {
  depth: 0,
  depthFar: 0.09,
  opaque: true,
  surface: {
    normal: [
      0,
      -1,
      0,
    ],
    baseReflectance: 0.45,
  },
}, sillRef);
</script>

<template>
  <div class="relative">
    <div ref="sillElement">
      <component
        :is="sill"
        class="w-full"
      />
    </div>
    <div
      class="absolute inset-x-0 bottom-(--room-sill-anchor) flex items-end justify-between px-[1%]"
    >
      <div class="flex items-end gap-2">
        <slot name="left" />
      </div>
      <slot name="center" />
      <div class="flex items-end gap-2">
        <slot name="right" />
      </div>
    </div>
  </div>
</template>
