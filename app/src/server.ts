import { createServer } from "node:http";
import { handler } from "./app.ts";

const port: number = Number(process.env.PORT) || 3000;
const server = createServer(handler);

server.listen(port, () => {
  console.log(`Listening on port ${port}`);
});

// Stop quickly when Docker sends SIGTERM during a deploy
process.on("SIGTERM", () => server.close(() => process.exit(0)));
