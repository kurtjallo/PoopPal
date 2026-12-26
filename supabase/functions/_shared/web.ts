/**
 * Lets the web app call a function from its own address. Any site may ask, because a request counts only with a login
 * in its header, and browsers never add that by themselves.
 */
export function forWeb(handle: (request: Request) => Promise<Response>) {
	return async (request: Request): Promise<Response> => {
		if (request.method === "OPTIONS") {
			return new Response(null, { status: 204, headers: {
				"Access-Control-Allow-Origin": "*",
				"Access-Control-Allow-Methods": "POST",
				"Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
				"Access-Control-Max-Age": "86400",
			} });
		}
		const response = await handle(request);
		response.headers.set("Access-Control-Allow-Origin", "*");
		return response;
	};
}
