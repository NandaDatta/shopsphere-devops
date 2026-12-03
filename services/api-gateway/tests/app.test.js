process.env.AUTH_SERVICE_URL = "http://127.0.0.1:5991";
process.env.PRODUCT_SERVICE_URL = "http://127.0.0.1:5992";
process.env.ORDER_SERVICE_URL = "http://127.0.0.1:5993";
process.env.PAYMENT_SERVICE_URL = "http://127.0.0.1:5994";

const request = require("supertest");
const app = require("../src/app");

const originalFetch = global.fetch;

describe("API Gateway", () => {
    describe("Health Check", () => {
        it("should return HTTP 200", async () => {
            const response = await request(app).get("/health");

            expect(response.status).toBe(200);
        });

        it("should return the correct health response", async () => {
            const response = await request(app).get("/health");

            expect(response.body).toEqual({
                success: true,
                service: "api-gateway",
                status: "healthy"
            });
        });
    });


describe("Dependency Readiness Check", () => {
    afterEach(() => {
        global.fetch = originalFetch;
    });

    it("should return HTTP 200 when all services are ready", async () => {
        global.fetch = jest.fn().mockResolvedValue({
            ok: true
        });

        const response = await request(app).get("/ready");

        expect(response.status).toBe(200);
        expect(response.body).toEqual({
            success: true,
            service: "api-gateway",
            status: "ready",
            dependencies: {
                auth: "ready",
                product: "ready",
                order: "ready",
                payment: "ready"
            }
        });

        expect(global.fetch).toHaveBeenCalledTimes(4);
    });

    it("should return HTTP 503 when a service is unavailable", async () => {
        global.fetch = jest.fn()
            .mockResolvedValueOnce({ ok: true })
            .mockRejectedValueOnce(new Error("Service unavailable"))
            .mockResolvedValueOnce({ ok: true })
            .mockResolvedValueOnce({ ok: true });

        const response = await request(app).get("/ready");

        expect(response.status).toBe(503);
        expect(response.body.success).toBe(false);
        expect(response.body.status).toBe("not_ready");
        expect(response.body.dependencies.product).toBe("not_ready");
    });
});

    describe("Security Middleware", () => {
        it("should include Helmet security headers", async () => {
            const response = await request(app).get("/health");

            expect(response.headers).toHaveProperty("x-content-type-options");
            expect(response.headers).toHaveProperty("x-frame-options");
        });

        it("should enable CORS headers", async () => {
            const response = await request(app)
                .get("/health")
                .set("Origin", "http://localhost:3000");

            expect(response.headers["access-control-allow-origin"]).toBe("*");
        });
    });
});
