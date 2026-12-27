"use client";
import { useEffect } from "react";
export default function Motion() {
  useEffect(() => {
    const root = document.documentElement;
    root.classList.add("js");
    let frame = 0;
    const update = () => { frame = 0; root.style.setProperty("--p", Math.min(1, window.scrollY / 280).toFixed(3)); };
    const onScroll = () => { frame ||= requestAnimationFrame(update); };
    update();
    window.addEventListener("scroll", onScroll, { passive: true });
    const io = new IntersectionObserver((list) => list.forEach((e) => {
      if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); }
    }), { threshold: 0.12 });
    document.querySelectorAll("[data-reveal]").forEach((el) => io.observe(el));
    return () => { window.removeEventListener("scroll", onScroll); cancelAnimationFrame(frame); io.disconnect(); };
  }, []);
  return null;
}
