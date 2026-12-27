import { config } from "@/lib/site";
export default function Privacy() {
  return (
    <main><section>
      <h1>Privacy</h1>
      <p>The SoundShare apps play your audio without saving or uploading it. The Android app does not request internet access.</p>
      <p>This website adds no analytics or cookies. The services that host the site and downloads may keep their own logs.</p>
      <p>If you email a report to {config.email}, we receive what you send.</p>
      <p><a href="/">Back to SoundShare</a></p>
    </section></main>
  );
}
