<script setup lang="ts">
import {
  useTemplateRef,
} from 'vue';
import {
  useLightBlocker,
} from '../../renderer';
import TeacupSvg from './assets/teacup.svg?component';

defineOptions({
  name: 'RoomTeacup',
});

const elementRef = useTemplateRef<HTMLElement>('element');

useLightBlocker(elementRef, {
  depth: 0.05,
});
</script>

<template>
  <div ref="element">
    <TeacupSvg class="w-full h-auto" />
  </div>
</template>
