require('dotenv').config();

const express = require('express');
const cors = require('cors');
const { auth } = require('./firebase');
const paymentRoutes = require('./payments');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors());
app.use(express.json());

app.use('/api/payments', paymentRoutes);

app.get('/', (req, res) => {
  res.json({
    message: 'SafeZone Payment Backend',
    status: 'running',
  });
});

app.get('/health', (req, res) => {
  res.json({
    status: 'ok',
    service: 'SafeZone Payment Backend',
  });
});

app.get('/health/firebase', async (req, res) => {
  try {
    await auth.listUsers(1);

    res.json({
      status: 'ok',
      firebase: 'connected',
      authentication: 'available',
    });
  } catch (error) {
    console.error('Firebase connection error:', error.message);

    res.status(500).json({
      status: 'error',
      firebase: 'connection_failed',
    });
  }
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`SafeZone backend running on port ${PORT}`);
});

