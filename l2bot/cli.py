"""CLI entry point for L2Bot."""

from __future__ import annotations

import asyncio
import logging
import sys

import click
import uvicorn

from l2bot.bot.engine import BotConfig, BotEngine


@click.group()
@click.option("--verbose", "-v", is_flag=True, help="Enable debug logging")
def main(verbose: bool) -> None:
    """L2Bot - Lineage 2 Bot Framework."""
    level = logging.DEBUG if verbose else logging.INFO
    logging.basicConfig(
        level=level,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
        handlers=[logging.StreamHandler(sys.stdout)],
    )


@main.command()
@click.option("--host", default="0.0.0.0", help="Dashboard bind host")
@click.option("--port", default=8080, help="Dashboard bind port")
@click.option("--reload", is_flag=True, help="Enable auto-reload")
def dashboard(host: str, port: int, reload: bool) -> None:
    """Start the web dashboard."""
    uvicorn.run(
        "l2bot.web.app:app",
        host=host,
        port=port,
        reload=reload,
        log_level="info",
    )


@main.command()
@click.option("--login-host", required=True, help="Login server host")
@click.option("--login-port", default=2106, help="Login server port")
@click.option("--username", required=True, help="Account username")
@click.option("--password", required=True, help="Account password")
@click.option("--server-id", default=1, help="Server ID to connect to")
@click.option("--char-index", default=0, help="Character index to select")
def connect(
    login_host: str,
    login_port: int,
    username: str,
    password: str,
    server_id: int,
    char_index: int,
) -> None:
    """Connect to L2 server and start bot (headless mode)."""
    config = BotConfig(
        login_host=login_host,
        login_port=login_port,
        username=username,
        password=password,
        server_id=server_id,
        char_index=char_index,
    )
    engine = BotEngine(config)

    async def run() -> None:
        success = await engine.login()
        if not success:
            click.echo("Login failed!", err=True)
            return
        click.echo(f"Logged in. Characters: {len(engine.game_client.characters)}")
        for i, c in enumerate(engine.game_client.characters):
            click.echo(f"  [{i}] {c.name} (Lv.{c.level})")

        await engine.select_character()
        click.echo(f"Playing as: {engine.world.me.name}")
        await engine.start_bot()

    try:
        asyncio.run(run())
    except KeyboardInterrupt:
        click.echo("\nShutting down...")


@main.command()
@click.argument("script_path")
@click.option("--login-host", required=True, help="Login server host")
@click.option("--login-port", default=2106, help="Login server port")
@click.option("--username", required=True, help="Account username")
@click.option("--password", required=True, help="Account password")
@click.option("--server-id", default=1, help="Server ID")
@click.option("--char-index", default=0, help="Character index")
def run_script(
    script_path: str,
    login_host: str,
    login_port: int,
    username: str,
    password: str,
    server_id: int,
    char_index: int,
) -> None:
    """Connect and run a Python script."""
    from l2bot.scripting.engine import ScriptEngine

    config = BotConfig(
        login_host=login_host,
        login_port=login_port,
        username=username,
        password=password,
        server_id=server_id,
        char_index=char_index,
    )
    engine = BotEngine(config)

    async def run() -> None:
        success = await engine.login()
        if not success:
            click.echo("Login failed!", err=True)
            return
        await engine.select_character()
        click.echo(f"Playing as: {engine.world.me.name}")

        # Start packet loop in background
        asyncio.create_task(engine.game_client.start_packet_loop())
        await asyncio.sleep(2)

        # Run the script
        se = ScriptEngine(engine)
        await se.run_script(script_path)

    try:
        asyncio.run(run())
    except KeyboardInterrupt:
        click.echo("\nShutting down...")


if __name__ == "__main__":
    main()
