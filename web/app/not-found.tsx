import type { Metadata } from "next";
import Link from "next/link";

export const metadata: Metadata = { title: "Not found" };

export default function NotFound() {
  return (
    <main className="landing">
      <div className="landing__inner">
        <p className="landing__kicker">Error 404</p>
        <h1 className="landing__title">No such place</h1>
        <div className="landing__rule" />
        <p className="landing__blurb">There is nothing buried at these coordinates.</p>
        <Link href="/" className="btn">
          Back to safety
        </Link>
      </div>
    </main>
  );
}
