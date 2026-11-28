import babel from '@rolldown/plugin-babel'
import react, { reactCompilerPreset } from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// HA_URL=http://homeassistant.local:8123 pnpm dev (or preview): Home Assistant's own addresses are passed on to it,
// so the page behaves as when Home Assistant serves it. Paddock's sign-in form can then be tried from here:
// leave the address of this server in the form.
const home = process.env.HA_URL
const proxy = home ? { '/auth': home, '/api': { target: home, ws: true } } : undefined

export default defineConfig({
  // Relative paths: the build works from any folder, e.g. Home Assistant's /local/paddock/
  base: './',
  plugins: [react(), babel({ presets: [reactCompilerPreset()] })],
  server: { proxy },
  preview: { proxy },
  build: {
    target: 'es2020',
    assetsInlineLimit: 0,
  },
})
