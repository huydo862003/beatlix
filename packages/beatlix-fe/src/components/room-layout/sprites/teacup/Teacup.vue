<script setup lang="ts">
import {
  useTemplateRef,
} from 'vue';
import TeacupSvg from './assets/teacup.svg?component';
import {
  useSceneEntity,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomTeacup',
});

const elementRef = useTemplateRef<HTMLElement>('element');

useSceneEntity('teacup', {
  depth: 0,
  opaque: true,
}, elementRef);
</script>

<template>
  <div ref="element">
    <TeacupSvg class="w-full h-auto" />
  </div>
</template>
