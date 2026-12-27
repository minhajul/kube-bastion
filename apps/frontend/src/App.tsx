import { useEffect, useState } from "react";

type Info = { service_name: string; message: string; api_version: string };

export function App() {
  const [info, setInfo] = useState<Info>();
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    const controller = new AbortController();
    fetch("/api/v1/info", { signal: controller.signal })
      .then((res) => {
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        return res.json() as Promise<Info>;
      })
      .then(setInfo)
      .catch(() => {
        if (!controller.signal.aborted) setFailed(true);
      });
    return () => controller.abort();
  }, []);

  return (
    <main>
      <h1>Kube Bastion</h1>
      {failed ? (
        <p role="alert">The backend is unavailable.</p>
      ) : info ? (
        <>
          <p>{info.message}</p>
          <p>
            {info.service_name} {info.api_version}
          </p>
        </>
      ) : (
        <p>Loading…</p>
      )}
    </main>
  );
}
