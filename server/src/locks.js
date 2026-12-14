// Bloqueos por objeto (guid -> userId). Puro: los tiempos de gracia los maneja server.js.
export function createLocks() {
  const owners = new Map();

  return {
    request(userId, guids) {
      return guids.map((guid) => {
        if (!owners.has(guid)) owners.set(guid, userId);
        return { guid, owner: owners.get(guid) };
      });
    },
    release(userId, guids) {
      return guids.filter((g) => owners.get(g) === userId && owners.delete(g));
    },
    releaseAll(userId) {
      const mine = [...owners].filter(([, u]) => u === userId).map(([g]) => g);
      mine.forEach((g) => owners.delete(g));
      return mine;
    },
    ownerOf: (guid) => owners.get(guid) ?? null,
    all: () => [...owners].map(([guid, owner]) => ({ guid, owner })),
  };
}
