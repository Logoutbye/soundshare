import { FiCheckCircle } from "react-icons/fi";
import { tested, mail } from "@/lib/site";
import { Nav, Footer } from "../chrome";

export const metadata = { title: "Tested devices · SoundShare" };

const deviceReport = [
  "Mac or phone model: ",
  "macOS or Android version: ",
  "SoundShare version: ",
  "First output (model and Bluetooth, wired, USB, or built-in): ",
  "Second output (model and Bluetooth, wired, USB, or built-in): ",
  "Did both outputs play? ",
  "Any delay, dropouts, or other issues? ",
  "Steps you tried: ",
].join("\r\n");

export default function Devices() {
  return (
    <>
      <Nav />
      <main>
        <section className="page">
          <h1>Tested devices</h1>
          <p>If your headphones work normally with your Mac or phone, they should work with SoundShare.</p>
          {tested.map((g) => (
            <div key={g.system} className="list">
              <h2>{g.system}</h2>
              <ul>{g.items.map((d) => <li key={d}><FiCheckCircle aria-hidden="true" />{d}</li>)}</ul>
            </div>
          ))}
          <p>On Android, use one Bluetooth headphone plus one wired.</p>
          <p><a href={mail("SoundShare device test", deviceReport)}>Tried another device? Tell us.</a></p>
          <h2 id="install">Install help</h2>
          <p><b>Mac:</b> open the DMG and drag SoundShare into Applications. This Apple silicon preview is ad hoc signed and has no Apple notarization. If macOS blocks the first launch, see <a href="https://support.apple.com/en-us/102445">Apple’s instructions for opening a trusted app</a>.</p>
          <p><b>Android:</b> open the debug preview APK. If Android prompts you, allow installs from the browser or file manager that opened it.</p>
        </section>
      </main>
      <Footer />
    </>
  );
}
