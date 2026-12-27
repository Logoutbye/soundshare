import { FiCheckCircle } from "react-icons/fi";
import { link, tested, mail } from "@/lib/site";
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
          <h3 id="mac-install">macOS first-launch help</h3>
          <p>This Apple silicon preview has no Apple notarization. If macOS says “Apple could not verify ‘SoundShare’ is free of malware,” follow these steps only for a copy from the <a href={`${link.github}/releases/latest`}>official SoundShare GitHub release</a>.</p>
          <ol>
            <li>Open the DMG and drag SoundShare into Applications.</li>
            <li>Open Terminal and run <code className="install-command">xattr -cr /Applications/SoundShare.app</code></li>
            <li>Open SoundShare from Applications again.</li>
          </ol>
          <p>The command clears the download quarantine flag and other extended attributes from the installed app. You can also use <a href="https://support.apple.com/en-us/102445">Open Anyway in Privacy &amp; Security</a>.</p>
          <h3>Android</h3>
          <p>Open the debug preview APK. If Android prompts you, allow installs from the browser or file manager that opened it.</p>
        </section>
      </main>
      <Footer />
    </>
  );
}
