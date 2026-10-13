"""Small backend-neutral helpers embedded into VM test scripts"""


def assert_device_mode(machine, device, uid=0, gid=6, mode="660"):
    actual = machine.succeed(f"stat -c '%u:%g:%a' {device}").strip()
    expected = f"{uid}:{gid}:{mode}"
    assert actual == expected, f"unexpected {device} metadata: {actual}, expected {expected}"


def assert_link(machine, link, device):
    machine.wait_until_succeeds(f"test -L {link}", timeout=30)
    actual = machine.succeed(f"readlink -f {link}").strip()
    assert actual == device, f"{link} resolves to {actual}, expected {device}"
