const admin = require("firebase-admin");
const functions = require("firebase-functions/v1");

admin.initializeApp();

const db = admin.firestore();
const WRITE_BATCH_LIMIT = 500;
const PRICE_FLOOR = 1;
const DEFAULT_TREND = "neutral";
const DEFAULT_VOLATILITY = 0.02;
const MIN_VOLATILITY = 0.001;
const MAX_VOLATILITY = 0.05;
const BASE_NOISE_RANGE = 0.005;
const MIN_NOISE_RANGE = 0.001;
const TREND_FACTORS = {
  bullish: 0.002,
  bearish: -0.002,
  neutral: 0,
};

exports.updateStockPrices = functions.pubsub
  .schedule("every 1 minutes")
  .onRun(async () => {
    const snapshot = await db.collection("stocks").get();

    if (snapshot.empty) {
      console.log("No stock documents found to update.");
      return null;
    }

    let batch = db.batch();
    let operationsInBatch = 0;
    let updatedStocks = 0;
    let skippedStocks = 0;

    for (const doc of snapshot.docs) {
      const data = doc.data();
      const currentPrice = readCurrentPrice(data);

      if (currentPrice === null) {
        skippedStocks += 1;
        console.warn(`Skipping ${doc.id}: no numeric price field found.`);
        continue;
      }

      const trend = readTrend(data);
      const volatility = readVolatility(data);
      const newPrice = calculateNewPrice(currentPrice, trend, volatility);

      batch.update(doc.ref, {
        price: newPrice,
        stockPrice: newPrice,
        current_price: newPrice,
        previous_price: roundPrice(currentPrice),
        updated_at: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      operationsInBatch += 1;
      updatedStocks += 1;

      if (operationsInBatch === WRITE_BATCH_LIMIT) {
        await batch.commit();
        batch = db.batch();
        operationsInBatch = 0;
      }
    }

    if (operationsInBatch > 0) {
      await batch.commit();
    }

    console.log(
      `Stock price update completed. Updated: ${updatedStocks}, skipped: ${skippedStocks}.`,
    );

    return null;
  });

function readCurrentPrice(data) {
  const candidateKeys = [
    "stockPrice",
    "price",
    "current_price",
    "currentPrice",
    "initial_price",
    "initialPrice",
  ];

  for (const key of candidateKeys) {
    const value = toNumber(data[key]);
    if (value !== null) {
      return value;
    }
  }

  return null;
}

function toNumber(value) {
  if (typeof value === "number" && Number.isFinite(value)) {
    return value;
  }

  if (typeof value === "string") {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) {
      return parsed;
    }
  }

  return null;
}

function readTrend(data) {
  if (typeof data.trend !== "string") {
    return DEFAULT_TREND;
  }

  const normalizedTrend = data.trend.trim().toLowerCase();
  return TREND_FACTORS[normalizedTrend] === undefined
    ? DEFAULT_TREND
    : normalizedTrend;
}

function readVolatility(data) {
  const volatility = toNumber(data.volatility);

  if (volatility === null) {
    return DEFAULT_VOLATILITY;
  }

  return clamp(volatility, MIN_VOLATILITY, MAX_VOLATILITY);
}

function calculateNewPrice(currentPrice, trend, volatility) {
  const safeCurrentPrice = Math.max(PRICE_FLOOR, currentPrice);
  const trendFactor = TREND_FACTORS[trend] ?? TREND_FACTORS[DEFAULT_TREND];
  const noiseRange = getNoiseRange(volatility);
  const randomNoise = randomBetween(-noiseRange, noiseRange);
  const updatedPrice = safeCurrentPrice +
    (safeCurrentPrice * trendFactor) +
    (safeCurrentPrice * randomNoise);

  return Math.max(PRICE_FLOOR, roundPrice(updatedPrice));
}

function getNoiseRange(volatility) {
  const scaledNoiseRange = BASE_NOISE_RANGE *
    (volatility / DEFAULT_VOLATILITY);

  return clamp(scaledNoiseRange, MIN_NOISE_RANGE, BASE_NOISE_RANGE);
}

function randomBetween(min, max) {
  return min + (Math.random() * (max - min));
}

function clamp(value, min, max) {
  return Math.min(Math.max(value, min), max);
}

function roundPrice(value) {
  return Number(value.toFixed(2));
}
