import { FiCheckCircle } from "react-icons/fi";
import { tested, mail } from "@/lib/site";
import { Nav, Footer } from "../chrome";

export const metadata = { title: "Tested devices · SoundShare" };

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
          <p><a href={mail("SoundShare works on my device")}>Tried another device? Tell us.</a></p>
          <h2 id="install">Install help</h2>
          <p><b>Mac:</b> if it is blocked, open System Settings, Privacy &amp; Security, then Open Anyway.</p>
          <p><b>Android:</b> allow installs from your browser or file manager.</p>
        </section>
      </main>
      <Footer />
    </>
  );
}
