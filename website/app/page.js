import { FaAndroid, FaApple, FaGithub } from "react-icons/fa6";
import { FiBluetooth, FiShield, FiUsers, FiVolume2 } from "react-icons/fi";
import { link } from "@/lib/site";
import { shot } from "@/lib/shots";
import Highlight from "./highlight";
import Motion from "./motion";
import { Laptop, Phone } from "./devices";
import { Nav, Footer } from "./chrome";

const steps = [
  [FiBluetooth, "Connect normally", "Pair your headphones in Bluetooth settings, then open SoundShare."],
  [FiVolume2, "Your own volume", "Use the slider or your headphone gestures. Only your volume changes."],
  [FiUsers, "Come and go", "Disconnect or join anytime. Everyone else keeps listening."],
  [FiShield, "Party Mode", "Helps stop one person’s tap from pausing the music for everyone."],
];

export default function Home() {
  const apps = [
    { id: "mac", name: "macOS", Icon: FaApple, line: "Wireless and wired headphones, together.", needs: "M series Macs · macOS 14 or later",
      art: <img className="pop" src={shot("mac")} alt="SoundShare on Mac, sharing to three headphones" /> },
    { id: "android", name: "Android", Icon: FaAndroid, line: "Wired and Bluetooth headphones, together.", needs: "Android 10 or later",
      art: <Phone src={shot("android")} /> },
  ];
  return (
    <>
      <Highlight />
      <Motion />
      <a className="logo" href="#main" aria-label="SoundShare, back to top">
        <picture><source media="(prefers-reduced-motion: reduce)" srcSet="/logo.svg" /><img src="/logo-animated.svg" alt="" /></picture>
      </a>
      <Nav />
      <main id="main">
        <section className="hero">
          <h1>Listen with me.</h1>
          <p>Play one sound on more than one pair of headphones.</p>
          <a className="btn get-mac" href={link.mac}><FaApple /> Download for macOS</a>
          <a className="btn alt get-android" href={link.android}><FaAndroid /> Download for Android</a>
          <div className="tilt"><Laptop src={shot("hero")} alt="SoundShare running on a Mac" /></div>
        </section>

        <section className="how" data-reveal>
          <h2>How it works on Mac</h2>
          <div className="steps">
            {steps.map(([Icon, title, text]) => <div key={title}><Icon aria-hidden="true" /><h3>{title}</h3><p>{text}</p></div>)}
          </div>
        </section>

        <section id="download" className="apps">
          {apps.map(({ id, name, Icon, line, needs, art }) => (
            <article key={id} className={`card card-${id}`} data-reveal>
              <div className="art">{art}</div>
              <h2><Icon aria-hidden="true" /> {name}</h2>
              <p>{line}</p>
              <a className="btn" href={link[id]}>Download {id === "mac" ? "DMG" : "APK"}</a>
              <small>{needs} · {id === "mac" ? <a href="/devices#mac-install">Mac won’t open the app?</a> : <a href="/devices#install">Install help</a>}</small>
            </article>
          ))}
        </section>

        <section className="source" data-reveal>
          <h2>Built in the open.</h2>
          <a className="btn" href={link.github}><FaGithub /> View on GitHub</a>
        </section>
      </main>
      <Footer />
    </>
  );
}
