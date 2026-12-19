// An unresolved Promise alone does not keep Node running. Fail instead of silently skipping later cases.
module.exports = async function withTimeout(name, run) {
  let timer;
  try {
    return await Promise.race([Promise.resolve().then(run), new Promise((_, reject) => {
      timer = setTimeout(() => reject(new Error('Test timed out: ' + name)), 10000);
    })]);
  } finally {
    clearTimeout(timer);
  }
};
