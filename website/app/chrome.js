import { FaGithub } from "react-icons/fa6";
import { FiMail } from "react-icons/fi";
import { link, mail } from "@/lib/site";
export const Icons = () => (
  <>
    <a href={link.github} aria-label="GitHub"><FaGithub /></a>
    <a href={mail("ShareSound")} aria-label="Email us"><FiMail /></a>
  </>
);
export const Nav = () => (
  <header className="nav">
    <a className="brand" href="/"><span>ShareSound</span></a>
    <nav><a href="/#download">Download</a><a href="/devices">Tested devices</a><Icons /></nav>
  </header>
);
export const Footer = () => (
  <footer><div><Icons /></div><a href="/devices">Tested devices</a><a href="/privacy">Privacy</a></footer>
);
