import React, {useEffect, useRef} from "react";
import {SegmentedControl, Switch as GlassSwitch} from "glisse";

export const Row = ({label, children}) => <div className="row"><span>{label}</span>{children}</div>;

export const Switch = props => <GlassSwitch dir="ltr" {...props}/>;

export function AnimatedValue({value, ...props}) {
  const element = useRef(null);
  const previous = useRef(value);
  useEffect(() => {
    if (previous.current === value) return;
    previous.current = value;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const animation = element.current?.animate(
      [{opacity: 0.5, transform: "translateY(2px)"}, {opacity: 1, transform: "translateY(0)"}],
      {duration: 200, easing: "cubic-bezier(.2,.75,.25,1)"});
    return () => animation?.cancel();
  }, [value]);
  return <bdi ref={element} {...props}>{value}</bdi>;
}

export const Segments = ({rtl, items, ...props}) =>
  <SegmentedControl dir="ltr" items={rtl ? [...items].reverse() : items} {...props}/>;
