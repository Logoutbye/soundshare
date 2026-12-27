"use client";
import { useEffect } from "react";
export default function Highlight() {
  useEffect(() => {
    const ua = navigator.userAgent;
    const os = /Android/.test(ua) ? "android" : /Macintosh/.test(ua) && navigator.maxTouchPoints < 2 ? "mac" : "";
    document.documentElement.dataset.os = os;
  }, []);
  return null;
}
