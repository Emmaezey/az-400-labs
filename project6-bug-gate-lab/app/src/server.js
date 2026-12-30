const { createServer } = require('./app');
const port = process.env.PORT || 8080;
createServer().listen(port, () => console.log(`Listening on ${port}`));
